import Foundation

/// The notification authorization states SpacedOut distinguishes on macOS.
/// Mirrors the system states without importing UserNotifications into Core.
/// `unknown` covers any future system state, which is treated as not permitted.
public enum NotificationAuthorizationState: Equatable, Sendable {
    case notDetermined
    case denied
    case authorized
    case provisional
    case unknown
}

/// Decides whether a due reminder may be shown as a native banner.
public enum NotificationBannerPolicy {
    /// Only full authorization permits banners on macOS.
    /// Provisional delivery is quiet: it appears in Notification Center history
    /// only, with no banner or sound. Denied and not-determined never permit banners.
    public static func permitsBanners(_ state: NotificationAuthorizationState) -> Bool {
        state == .authorized
    }
}
