import Foundation

public enum FocusSessionStatus: String, Codable, Sendable, CaseIterable {
    case planned
    case running
    case paused
    case onBreak
    case ended
}

public enum FocusCompletionOutcome: String, Codable, Sendable, CaseIterable {
    case completed
    case partial
    case blocked
    case ended
}

public enum FocusInterruptionKind: String, Codable, Sendable, CaseIterable {
    case userPause
    case userBreak
    case appRestart
    case systemSleep
}

public enum FocusProgressKind: String, Codable, Sendable, CaseIterable {
    case sessionStarted
    case sessionPaused
    case sessionResumed
    case breakStarted
    case breakEnded
    case milestoneCompleted
    case progressReported
    case sessionEnded
}

public struct FocusAmbition: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var purpose: String
    public let createdAt: Date

    public init(id: UUID = UUID(), title: String, purpose: String, createdAt: Date) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.purpose = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        self.createdAt = createdAt
    }
}

public struct FocusMilestone: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var completedAt: Date?

    public init(id: UUID = UUID(), title: String, completedAt: Date? = nil) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.completedAt = completedAt
    }
}

public struct FocusCommitment: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let ambitionID: UUID?
    public var title: String
    public var estimatedDurationSeconds: Int
    public var milestones: [FocusMilestone]
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        ambitionID: UUID? = nil,
        title: String,
        estimatedDurationSeconds: Int,
        milestones: [FocusMilestone] = [],
        createdAt: Date
    ) {
        self.id = id
        self.ambitionID = ambitionID
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.estimatedDurationSeconds = max(1, estimatedDurationSeconds)
        self.milestones = milestones
        self.createdAt = createdAt
    }
}

public struct FocusInterval: Codable, Equatable, Sendable {
    public let startedAt: Date
    public let endedAt: Date

    public init(startedAt: Date, endedAt: Date) {
        self.startedAt = startedAt
        self.endedAt = endedAt
    }
}

public struct FocusInterruptionEvent: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let kind: FocusInterruptionKind
    public let timestamp: Date

    public init(id: UUID = UUID(), kind: FocusInterruptionKind, timestamp: Date) {
        self.id = id
        self.kind = kind
        self.timestamp = timestamp
    }
}

public struct FocusProgressEvent: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let kind: FocusProgressKind
    public let timestamp: Date
    public let milestoneID: UUID?
    public let outcome: FocusCompletionOutcome?

    public init(
        id: UUID = UUID(),
        kind: FocusProgressKind,
        timestamp: Date,
        milestoneID: UUID? = nil,
        outcome: FocusCompletionOutcome? = nil
    ) {
        self.id = id
        self.kind = kind
        self.timestamp = timestamp
        self.milestoneID = milestoneID
        self.outcome = outcome
    }

}

public struct FocusProgressReport: Codable, Equatable, Sendable {
    public let completedThrough: String
    public let remaining: String
    public let recordedAt: Date

    public init(completedThrough: String, remaining: String, recordedAt: Date) {
        self.completedThrough = completedThrough.trimmingCharacters(in: .whitespacesAndNewlines)
        self.remaining = remaining.trimmingCharacters(in: .whitespacesAndNewlines)
        self.recordedAt = recordedAt
    }

}

public struct FocusReflection: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let sessionID: UUID
    public let outcome: FocusCompletionOutcome
    public let completedThrough: String
    public let remaining: String
    public let learned: String
    public let nextAdjustment: String
    public let recordedAt: Date

    public init(
        id: UUID = UUID(),
        sessionID: UUID,
        outcome: FocusCompletionOutcome,
        completedThrough: String,
        remaining: String,
        learned: String,
        nextAdjustment: String,
        recordedAt: Date
    ) {
        self.id = id
        self.sessionID = sessionID
        self.outcome = outcome
        self.completedThrough = completedThrough.trimmingCharacters(in: .whitespacesAndNewlines)
        self.remaining = remaining.trimmingCharacters(in: .whitespacesAndNewlines)
        self.learned = learned.trimmingCharacters(in: .whitespacesAndNewlines)
        self.nextAdjustment = nextAdjustment.trimmingCharacters(in: .whitespacesAndNewlines)
        self.recordedAt = recordedAt
    }
}

public struct FocusGrowthSummary: Equatable, Sendable {
    public let completedSessions: Int
    public let partialSessions: Int
    public let blockedSessions: Int
    public let endedSessions: Int
    public let completedMilestones: Int
    public let reflectionCount: Int

    public init(
        completedSessions: Int,
        partialSessions: Int,
        blockedSessions: Int,
        endedSessions: Int,
        completedMilestones: Int,
        reflectionCount: Int
    ) {
        self.completedSessions = completedSessions
        self.partialSessions = partialSessions
        self.blockedSessions = blockedSessions
        self.endedSessions = endedSessions
        self.completedMilestones = completedMilestones
        self.reflectionCount = reflectionCount
    }
}

public struct FocusSession: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let commitmentID: UUID
    public var status: FocusSessionStatus
    public let createdAt: Date
    public var startedAt: Date?
    public var pausedAt: Date?
    public var breakStartedAt: Date?
    public var endedAt: Date?
    public var outcome: FocusCompletionOutcome?
    public var activeIntervals: [FocusInterval]
    public var runningStartedAt: Date?
    public var interruptionEvents: [FocusInterruptionEvent]
    public var progressEvents: [FocusProgressEvent]
    public var progressReport: FocusProgressReport?

    public init(
        id: UUID = UUID(),
        commitmentID: UUID,
        createdAt: Date
    ) {
        self.id = id
        self.commitmentID = commitmentID
        self.status = .planned
        self.createdAt = createdAt
        self.startedAt = nil
        self.pausedAt = nil
        self.breakStartedAt = nil
        self.endedAt = nil
        self.outcome = nil
        self.activeIntervals = []
        self.runningStartedAt = nil
        self.interruptionEvents = []
        self.progressEvents = []
        self.progressReport = nil
    }

    public func elapsedSeconds(at now: Date) -> TimeInterval {
        var total = activeIntervals.reduce(0) {
            $0 + max(0, $1.endedAt.timeIntervalSince($1.startedAt))
        }
        if status == .running, let runningStartedAt {
            total += max(0, now.timeIntervalSince(runningStartedAt))
        }
        return total
    }
}

public struct FocusAccountabilityState: Codable, Equatable, Sendable {
    public var ambitions: [FocusAmbition]
    public var commitments: [FocusCommitment]
    public var sessions: [FocusSession]
    public var reflections: [FocusReflection]

    public init(
        ambitions: [FocusAmbition] = [],
        commitments: [FocusCommitment] = [],
        sessions: [FocusSession] = [],
        reflections: [FocusReflection] = []
    ) {
        self.ambitions = ambitions
        self.commitments = commitments
        self.sessions = sessions
        self.reflections = reflections
    }
}

public enum FocusAccountabilityError: Error, Equatable, Sendable {
    case commitmentNotFound
    case ambitionNotFound
    case sessionNotFound
    case milestoneNotFound
    case invalidTransition(from: FocusSessionStatus, action: String)
    case emptyTaskTitle
    case emptyMilestoneTitle
    case emptyProgressReport
    case emptyReflection
}

@MainActor
public final class FocusAccountabilityManager {
    public private(set) var state: FocusAccountabilityState

    public init(state: FocusAccountabilityState = FocusAccountabilityState()) {
        self.state = state
    }

    public var commitments: [FocusCommitment] { state.commitments }
    public var sessions: [FocusSession] { state.sessions }
    public var ambitions: [FocusAmbition] { state.ambitions }
    public var reflections: [FocusReflection] { state.reflections }

    public func createAmbition(title: String, purpose: String, at now: Date) throws -> FocusAmbition {
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedTitle.isEmpty else { throw FocusAccountabilityError.emptyTaskTitle }
        let ambition = FocusAmbition(
            title: cleanedTitle,
            purpose: purpose,
            createdAt: now
        )
        state.ambitions.append(ambition)
        return ambition
    }

    public func createCommitment(
        title: String,
        estimatedDurationSeconds: Int,
        milestoneTitles: [String],
        at now: Date,
        ambitionID: UUID? = nil
    ) throws -> FocusCommitment {
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedTitle.isEmpty else { throw FocusAccountabilityError.emptyTaskTitle }
        if let ambitionID,
           !state.ambitions.contains(where: { $0.id == ambitionID }) {
            throw FocusAccountabilityError.ambitionNotFound
        }

        let milestones = try milestoneTitles.map { rawTitle in
            let cleaned = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { throw FocusAccountabilityError.emptyMilestoneTitle }
            return FocusMilestone(title: cleaned)
        }
        let commitment = FocusCommitment(
            ambitionID: ambitionID,
            title: cleanedTitle,
            estimatedDurationSeconds: estimatedDurationSeconds,
            milestones: milestones,
            createdAt: now
        )
        state.commitments.append(commitment)
        return commitment
    }

    @discardableResult
    public func startSession(commitmentID: UUID, at now: Date) throws -> FocusSession {
        guard state.commitments.contains(where: { $0.id == commitmentID }) else {
            throw FocusAccountabilityError.commitmentNotFound
        }
        var session = FocusSession(commitmentID: commitmentID, createdAt: now)
        session.status = .running
        session.startedAt = now
        session.runningStartedAt = now
        session.progressEvents.append(
            FocusProgressEvent(kind: .sessionStarted, timestamp: now)
        )
        state.sessions.append(session)
        return session
    }

    public func pauseSession(id: UUID, at now: Date) throws {
        try mutateSession(id: id) { session in
            try require(session.status == .running, from: session.status, action: "pause")
            session.activeIntervals.append(
                FocusInterval(startedAt: session.runningStartedAt ?? now, endedAt: now)
            )
            session.runningStartedAt = nil
            session.pausedAt = now
            session.status = .paused
            session.interruptionEvents.append(
                FocusInterruptionEvent(kind: .userPause, timestamp: now)
            )
            session.progressEvents.append(
                FocusProgressEvent(kind: .sessionPaused, timestamp: now)
            )
        }
    }

    public func resumeSession(id: UUID, at now: Date) throws {
        try mutateSession(id: id) { session in
            try require(session.status == .paused, from: session.status, action: "resume")
            session.pausedAt = nil
            session.runningStartedAt = now
            session.status = .running
            session.progressEvents.append(
                FocusProgressEvent(kind: .sessionResumed, timestamp: now)
            )
        }
    }

    public func beginBreak(id: UUID, at now: Date) throws {
        try mutateSession(id: id) { session in
            try require(session.status == .running, from: session.status, action: "begin break")
            session.activeIntervals.append(
                FocusInterval(startedAt: session.runningStartedAt ?? now, endedAt: now)
            )
            session.runningStartedAt = nil
            session.breakStartedAt = now
            session.status = .onBreak
            session.interruptionEvents.append(
                FocusInterruptionEvent(kind: .userBreak, timestamp: now)
            )
            session.progressEvents.append(
                FocusProgressEvent(kind: .breakStarted, timestamp: now)
            )
        }
    }

    public func endBreak(id: UUID, at now: Date) throws {
        try mutateSession(id: id) { session in
            try require(session.status == .onBreak, from: session.status, action: "end break")
            session.breakStartedAt = nil
            session.runningStartedAt = now
            session.status = .running
            session.progressEvents.append(
                FocusProgressEvent(kind: .breakEnded, timestamp: now)
            )
        }
    }

    public func recordInterruption(
        sessionID: UUID,
        kind: FocusInterruptionKind,
        at now: Date
    ) throws {
        try mutateSession(id: sessionID) { session in
            session.interruptionEvents.append(
                FocusInterruptionEvent(kind: kind, timestamp: now)
            )
        }
    }

    public func completeMilestone(
        commitmentID: UUID,
        milestoneID: UUID,
        sessionID: UUID?,
        at now: Date
    ) throws {
        guard let commitmentIndex = state.commitments.firstIndex(where: { $0.id == commitmentID }) else {
            throw FocusAccountabilityError.commitmentNotFound
        }

        guard let milestoneIndex = state.commitments[commitmentIndex].milestones.firstIndex(where: { $0.id == milestoneID }) else {
            throw FocusAccountabilityError.milestoneNotFound
        }
        state.commitments[commitmentIndex].milestones[milestoneIndex].completedAt = now

        if let sessionID {
            try mutateSession(id: sessionID) { session in
                try require(session.status != .ended, from: session.status, action: "complete milestone")
                session.progressEvents.append(
                    FocusProgressEvent(
                        kind: .milestoneCompleted,
                        timestamp: now,
                        milestoneID: milestoneID
                    )
                )
            }
        }
    }

    public func recordProgress(
        sessionID: UUID,
        completedThrough: String,
        remaining: String,
        at now: Date
    ) throws {
        let cleanedCompletedThrough = completedThrough.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedRemaining = remaining.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedCompletedThrough.isEmpty, !cleanedRemaining.isEmpty else {
            throw FocusAccountabilityError.emptyProgressReport
        }
        try mutateSession(id: sessionID) { session in
            try require(session.status != .ended, from: session.status, action: "record progress")
            session.progressReport = FocusProgressReport(
                completedThrough: cleanedCompletedThrough,
                remaining: cleanedRemaining,
                recordedAt: now
            )
            session.progressEvents.append(
                FocusProgressEvent(kind: .progressReported, timestamp: now)
            )
        }
    }

    public func recordReflection(
        sessionID: UUID,
        outcome: FocusCompletionOutcome,
        completedThrough: String,
        remaining: String,
        learned: String,
        nextAdjustment: String,
        at now: Date
    ) throws {
        guard let session = state.sessions.first(where: { $0.id == sessionID }) else {
            throw FocusAccountabilityError.sessionNotFound
        }
        guard session.status == .ended, session.outcome == outcome else {
            throw FocusAccountabilityError.invalidTransition(from: session.status, action: "record reflection")
        }
        let cleanedCompletedThrough = completedThrough.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedRemaining = remaining.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedLearned = learned.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedAdjustment = nextAdjustment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedCompletedThrough.isEmpty,
              !cleanedRemaining.isEmpty,
              !cleanedLearned.isEmpty,
              !cleanedAdjustment.isEmpty else {
            throw FocusAccountabilityError.emptyReflection
        }
        state.reflections.append(
            FocusReflection(
                sessionID: sessionID,
                outcome: outcome,
                completedThrough: cleanedCompletedThrough,
                remaining: cleanedRemaining,
                learned: cleanedLearned,
                nextAdjustment: cleanedAdjustment,
                recordedAt: now
            )
        )
    }

    public func growthSummary() -> FocusGrowthSummary {
        let completed = state.sessions.filter { $0.outcome == .completed }.count
        let partial = state.sessions.filter { $0.outcome == .partial }.count
        let blocked = state.sessions.filter { $0.outcome == .blocked }.count
        let ended = state.sessions.filter { $0.outcome == .ended }.count
        let milestones = state.commitments.reduce(0) { count, commitment in
            count + commitment.milestones.filter { $0.completedAt != nil }.count
        }
        return FocusGrowthSummary(
            completedSessions: completed,
            partialSessions: partial,
            blockedSessions: blocked,
            endedSessions: ended,
            completedMilestones: milestones,
            reflectionCount: state.reflections.count
        )
    }

    public func endSession(
        id: UUID,
        outcome: FocusCompletionOutcome,
        at now: Date
    ) throws {
        try mutateSession(id: id) { session in
            try require(
                session.status == .running || session.status == .paused || session.status == .onBreak,
                from: session.status,
                action: "end"
            )
            if session.status == .running {
                session.activeIntervals.append(
                    FocusInterval(startedAt: session.runningStartedAt ?? now, endedAt: now)
                )
            }
            session.runningStartedAt = nil
            session.pausedAt = nil
            session.breakStartedAt = nil
            session.endedAt = now
            session.outcome = outcome
            session.status = .ended
            session.progressEvents.append(
                FocusProgressEvent(kind: .sessionEnded, timestamp: now, outcome: outcome)
            )
        }
    }

    public func elapsedSeconds(sessionID: UUID, at now: Date) throws -> TimeInterval {
        guard let session = state.sessions.first(where: { $0.id == sessionID }) else {
            throw FocusAccountabilityError.sessionNotFound
        }
        return session.elapsedSeconds(at: now)
    }

    private func mutateSession(
        id: UUID,
        operation: (inout FocusSession) throws -> Void
    ) throws {
        guard let index = state.sessions.firstIndex(where: { $0.id == id }) else {
            throw FocusAccountabilityError.sessionNotFound
        }
        try operation(&state.sessions[index])
    }

    private func require(
        _ condition: @autoclosure () -> Bool,
        from status: FocusSessionStatus,
        action: String
    ) throws {
        guard condition() else {
            throw FocusAccountabilityError.invalidTransition(from: status, action: action)
        }
    }
}
