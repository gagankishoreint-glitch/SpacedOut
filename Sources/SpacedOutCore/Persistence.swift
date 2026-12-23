import Foundation

public protocol StatePersisting: Sendable {
    func load() throws -> PersistedState
    func save(_ state: PersistedState) throws
    /// Deletes damaged-file backups kept beside the store (Phase 5, B). Called by Reset Everything.
    func removeRecoveryBackups()
}

extension StatePersisting {
    /// Stores that keep no backups have nothing to remove.
    public func removeRecoveryBackups() {}
}

/// Bounded retention for damaged-file backups (Phase 8, B). Pure, so it can be tested without a file system.
///
/// A backup is named `state.corrupt.<epoch>.json`. If that name is already taken by different bytes, a short
/// unique suffix is added (`state.corrupt.<epoch>.<suffix>.json`). Only names that match this scheme are ever
/// pruned, so unrelated files in the same folder are never touched.
public enum RecoveryBackupPolicy {
    /// Provisional limit on kept backups. Changing it is a release decision; see docs/PHASE8_INTEGRATION_AUDIT.md.
    public static let keepCount = 5

    static let prefix = "state.corrupt."
    static let suffix = ".json"

    /// True for names this policy owns.
    public static func owns(_ name: String) -> Bool {
        epoch(of: name) != nil
    }

    /// The epoch second embedded in a backup name, or nil for names this policy does not own.
    public static func epoch(of name: String) -> Int? {
        guard name.hasPrefix(prefix), name.hasSuffix(suffix) else { return nil }
        let body = name.dropFirst(prefix.count).dropLast(suffix.count)
        guard let first = body.split(separator: ".", maxSplits: 1).first else { return nil }
        return Int(first)
    }

    /// The name for a new backup. `existing` is the set of names already present.
    public static func backupName(epoch: Int, existing: Set<String>, uniqueSuffix: String) -> String {
        let plain = "\(prefix)\(epoch)\(suffix)"
        if !existing.contains(plain) { return plain }
        return "\(prefix)\(epoch).\(uniqueSuffix)\(suffix)"
    }

    /// Names to remove so that only the newest `keep` owned backups remain.
    /// Newest is decided by epoch, then by name, so the result is deterministic.
    public static func namesToPrune(_ names: [String], keep: Int = keepCount) -> [String] {
        let owned = names.filter(owns).sorted { lhs, rhs in
            let a = epoch(of: lhs) ?? 0
            let b = epoch(of: rhs) ?? 0
            if a != b { return a > b }
            return lhs > rhs
        }
        guard owned.count > keep else { return [] }
        return Array(owned.dropFirst(max(0, keep)))
    }
}

public final class AtomicJSONStore: StatePersisting, @unchecked Sendable {
    public let fileURL: URL
    private let fileManager: FileManager
    private let now: @Sendable () -> Date
    private let lock = NSLock()

    /// `now` supplies the backup timestamp. It defaults to the system clock and is injectable for tests.
    public init(
        fileURL: URL? = nil,
        fileManager: FileManager = .default,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.fileManager = fileManager
        self.now = now
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.fileURL = base
                .appendingPathComponent("SpacedOut", isDirectory: true)
                .appendingPathComponent("state.json", isDirectory: false)
        }
    }

    public func load() throws -> PersistedState {
        lock.lock()
        defer { lock.unlock() }

        guard fileManager.fileExists(atPath: fileURL.path) else {
            return PersistedState()
        }

        let data = try Data(contentsOf: fileURL)
        guard !data.isEmpty else {
            return PersistedState()
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        do {
            return try decoder.decode(PersistedState.self, from: data)
        } catch {
            // Keep a copy of the damaged data instead of silently wiping history, then fail the load as before.
            preserveDamagedData(data)
            throw error
        }
    }

    public func save(_ state: PersistedState) throws {
        lock.lock()
        defer { lock.unlock() }

        let parentDir = fileURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: parentDir, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(state)

        let tempURL = parentDir.appendingPathComponent(".state.\(UUID().uuidString).tmp")
        try data.write(to: tempURL, options: .atomic)

        if fileManager.fileExists(atPath: fileURL.path) {
            _ = try fileManager.replaceItemAt(fileURL, withItemAt: tempURL)
        } else {
            try fileManager.moveItem(at: tempURL, to: fileURL)
        }
    }

    public func removeRecoveryBackups() {
        lock.lock()
        defer { lock.unlock() }
        let directory = fileURL.deletingLastPathComponent()
        for name in ownedBackupNames(in: directory) {
            try? fileManager.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    /// Caller must hold `lock`. Keeps one copy per distinct damaged payload and prunes to the policy limit.
    private func preserveDamagedData(_ data: Data) {
        let directory = fileURL.deletingLastPathComponent()
        let existing = ownedBackupNames(in: directory)
        let alreadyKept = existing.contains { name in
            fileManager.contents(atPath: directory.appendingPathComponent(name).path) == data
        }
        if !alreadyKept {
            let epoch = Int(now().timeIntervalSince1970)
            let name = RecoveryBackupPolicy.backupName(
                epoch: epoch,
                existing: Set(existing),
                uniqueSuffix: String(UUID().uuidString.prefix(8)).lowercased()
            )
            try? data.write(to: directory.appendingPathComponent(name), options: .atomic)
        }
        pruneBackups(in: directory)
    }

    /// Caller must hold `lock`.
    private func pruneBackups(in directory: URL) {
        let names = ownedBackupNames(in: directory)
        for name in RecoveryBackupPolicy.namesToPrune(names) {
            try? fileManager.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    private func ownedBackupNames(in directory: URL) -> [String] {
        guard let names = try? fileManager.contentsOfDirectory(atPath: directory.path) else { return [] }
        return names.filter(RecoveryBackupPolicy.owns)
    }
}

public final class InMemoryStateStore: StatePersisting, @unchecked Sendable {
    private let lock = NSLock()
    private var state: PersistedState

    public init(initialState: PersistedState = PersistedState()) {
        self.state = initialState
    }

    public func load() throws -> PersistedState {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    public func save(_ state: PersistedState) throws {
        lock.lock()
        defer { lock.unlock() }
        self.state = state
    }
}
