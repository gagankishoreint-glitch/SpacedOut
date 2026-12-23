import Foundation
import Observation
import SpacedOutCore
import UserNotifications

@MainActor
@Observable
final class NotificationService {
    private static let categoryIdentifier = "SPACEDOUT_REMINDER"
    private static let helpStartCategoryIdentifier = "SPACEDOUT_HELP_START"
    private static let completeActionID = "SPACEDOUT_COMPLETE"
    private static let skipActionID = "SPACEDOUT_SKIP"
    private static let snooze5ActionID = "SPACEDOUT_SNOOZE_5M"
    private static let startActionID = "SPACEDOUT_START_2M"
    private static let laterActionID = "SPACEDOUT_HELP_LATER"
    private static let alreadyDoneActionID = "SPACEDOUT_ALREADY_DONE"

    var onAction: (@MainActor @Sendable (UUID, String) -> Void)?
    private(set) var lastPermissionError: String?
    /// Banner authorization as last read from the system. Nil until read. Only `true` means banners can be relied on (U1 integration fix).
    private(set) var bannersAuthorized: Bool?
    /// Whether a due reminder can be shown as a native banner. Otherwise the widget is the visible fallback.
    var bannersAvailable: Bool { isSupportedInCurrentBundle && bannersAuthorized == true }

    private var delegateProxy: DelegateProxy?

    var isSupportedInCurrentBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    func configure() {
        guard isSupportedInCurrentBundle else { return }
        let center = UNUserNotificationCenter.current()
        let proxy = DelegateProxy { [weak self] reminderID, actionID in
            self?.onAction?(reminderID, actionID)
        }
        self.delegateProxy = proxy
        center.delegate = proxy

        let completeAction = UNNotificationAction(
            identifier: Self.completeActionID,
            title: "Complete",
            options: []
        )
        let skipAction = UNNotificationAction(
            identifier: Self.skipActionID,
            title: "Skip",
            options: []
        )
        let snoozeAction = UNNotificationAction(
            identifier: Self.snooze5ActionID,
            title: "Snooze +5m",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryIdentifier,
            actions: [completeAction, snoozeAction, skipAction],
            intentIdentifiers: [],
            options: []
        )

        let startAction = UNNotificationAction(
            identifier: Self.startActionID,
            title: "Start 2 min",
            options: []
        )
        let laterAction = UNNotificationAction(
            identifier: Self.laterActionID,
            title: "Not now",
            options: []
        )
        let alreadyDoneAction = UNNotificationAction(
            identifier: Self.alreadyDoneActionID,
            title: "Complete",
            options: []
        )
        let helpStartCategory = UNNotificationCategory(
            identifier: Self.helpStartCategoryIdentifier,
            actions: [startAction, laterAction, alreadyDoneAction, skipAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category, helpStartCategory])
    }

    func requestPermissionIfNeeded() async {
        guard isSupportedInCurrentBundle else { return }
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            bannersAuthorized = granted
            lastPermissionError = granted ? nil : "Notifications are off for SpacedOut. Due reminders stay visible in the SpacedOut widget or menu bar."
        } catch {
            bannersAuthorized = false
            lastPermissionError = error.localizedDescription
        }
    }

    /// Reads the current system authorization, so Settings and alert routing follow changes made in System Settings.
    func refreshAuthorizationStatus() async {
        guard isSupportedInCurrentBundle else {
            bannersAuthorized = false
            return
        }
        let authorized: Bool = await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                let state = NotificationAuthorizationState(settings.authorizationStatus)
                continuation.resume(returning: NotificationBannerPolicy.permitsBanners(state))
            }
        }
        bannersAuthorized = authorized
    }

    func postDueBanner(
        for reminder: ReminderItem,
        soundEnabled: Bool = true,
        offersQuietStart: Bool = true,
        onSubmissionFailure: (@MainActor @Sendable () -> Void)? = nil
    ) {
        guard isSupportedInCurrentBundle else {
            onSubmissionFailure?()
            return
        }
        let center = UNUserNotificationCenter.current()

        let content = UNMutableNotificationContent()
        if reminder.hasFirstStep {
            content.title = reminder.firstStep ?? reminder.displayTitle
            content.subtitle = reminder.displayTitle
            content.body = offersQuietStart ? "Start with this small step." : "Complete, skip, or move this reminder."
            content.categoryIdentifier = offersQuietStart ? Self.helpStartCategoryIdentifier : Self.categoryIdentifier
        } else {
            content.title = "SpacedOut"
            content.subtitle = reminder.displayTitle
            content.body = "Timer finished (\(ReminderItem.formatDuration(reminder.durationSeconds)))."
            content.categoryIdentifier = Self.categoryIdentifier
        }
        content.sound = soundEnabled ? .default : nil

        let request = UNNotificationRequest(
            identifier: reminder.id.uuidString,
            content: content,
            trigger: nil
        )
        add(request, to: center, onFailure: onSubmissionFailure)
    }

    func postPreAlertBanner(for reminder: ReminderItem, secondsRemaining: Int) {
        guard isSupportedInCurrentBundle else { return }
        let center = UNUserNotificationCenter.current()

        let content = UNMutableNotificationContent()
        content.title = "Heads up · \(secondsRemaining)s left"
        content.body = reminder.displayTitle
        content.categoryIdentifier = Self.categoryIdentifier

        let request = UNNotificationRequest(
            identifier: "prealert-\(reminder.id.uuidString)",
            content: content,
            trigger: nil
        )
        add(request, to: center)
    }

    func clearDelivered(for reminderID: UUID) {
        guard isSupportedInCurrentBundle else { return }
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [
            reminderID.uuidString,
            "prealert-\(reminderID.uuidString)"
        ])
    }

    private func add(
        _ request: UNNotificationRequest,
        to center: UNUserNotificationCenter,
        onFailure: (@MainActor @Sendable () -> Void)? = nil
    ) {
        center.add(request) { [weak self] error in
            guard let error else { return }
            Task { @MainActor [weak self] in
                self?.lastPermissionError = error.localizedDescription
                onFailure?()
            }
        }
    }

    static func isCompleteAction(_ actionID: String) -> Bool { actionID == completeActionID }
    static func isSkipAction(_ actionID: String) -> Bool { actionID == skipActionID }
    static func isSnoozeAction(_ actionID: String) -> Bool { actionID == snooze5ActionID }
    static func isStartAction(_ actionID: String) -> Bool { actionID == startActionID }
    static func isLaterAction(_ actionID: String) -> Bool { actionID == laterActionID }
    static func isAlreadyDoneAction(_ actionID: String) -> Bool { actionID == alreadyDoneActionID }
    static func isDismissAction(_ actionID: String) -> Bool {
        actionID == UNNotificationDismissActionIdentifier
    }

    private final class DelegateProxy: NSObject, UNUserNotificationCenterDelegate, Sendable {
        private let handler: @MainActor @Sendable (UUID, String) -> Void

        init(handler: @escaping @MainActor @Sendable (UUID, String) -> Void) {
            self.handler = handler
        }

        func userNotificationCenter(
            _ center: UNUserNotificationCenter,
            willPresent notification: UNNotification
        ) async -> UNNotificationPresentationOptions {
            [.banner, .sound]
        }

        func userNotificationCenter(
            _ center: UNUserNotificationCenter,
            didReceive response: UNNotificationResponse
        ) async {
            let rawID = response.notification.request.identifier
                .replacingOccurrences(of: "prealert-", with: "")
            guard let uuid = UUID(uuidString: rawID) else { return }
            let actionID = response.actionIdentifier
            let callback = handler
            await MainActor.run {
                callback(uuid, actionID)
            }
        }
    }
}

extension NotificationAuthorizationState {
    /// Maps the system status. `.ephemeral` is not used: it is unavailable on macOS.
    init(_ status: UNAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .denied: self = .denied
        case .authorized: self = .authorized
        case .provisional: self = .provisional
        @unknown default: self = .unknown
        }
    }
}
