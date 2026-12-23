import Foundation

/// How much attention a due reminder requests (Phase 4, U1).
/// Independent of `QuietStartMode`; changing one never changes the other.
public enum AlertIntensity: String, Codable, Sendable, CaseIterable, Identifiable {
    case gentle
    case prominent
    case fullAttention

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .gentle: return "Gentle"
        case .prominent: return "Prominent"
        case .fullAttention: return "Full attention"
        }
    }

    public var subtitle: String {
        switch self {
        case .gentle:
            return "A native notification banner and sound. The widget stays closed until you open it."
        case .prominent:
            return "A native notification banner and sound, and the floating widget opens when a reminder is due."
        case .fullAttention:
            return "Not available in this build. Ordinary alerts stay non-blocking so other apps remain usable."
        }
    }

    /// Full attention would block other apps, which this build does not allow for ordinary alerts.
    public var isAvailableInCurrentBuild: Bool {
        self != .fullAttention
    }

    /// The intensity the app actually applies in this build.
    public var effectiveInBuild: AlertIntensity {
        isAvailableInCurrentBuild ? self : .prominent
    }

    public var opensWidgetWhenDue: Bool {
        effectiveInBuild == .prominent
    }

    /// Settings written before U1 have no intensity field. Every legacy notification style
    /// already opened the widget when a reminder was due, so existing users keep that behavior.
    public static func migratedFromLegacyStyle(_ style: NotificationStyle) -> AlertIntensity {
        _ = style
        return .prominent
    }
}

/// Whether the quiet "Start 2 min" countdown is offered (Phase 4, U1).
/// Independent of `AlertIntensity`.
public enum QuietStartMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case nonblocking
    case focused
    case disabled

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .nonblocking: return "Nonblocking"
        case .focused: return "Focused"
        case .disabled: return "Disabled"
        }
    }

    public var subtitle: String {
        switch self {
        case .nonblocking:
            return "Offers a 2-minute start. The countdown appears in the widget and never blocks other apps."
        case .focused:
            return "Not available in this build. A larger foreground alert would block other apps."
        case .disabled:
            return "No start action. Due reminders offer Complete, Skip, and Not now only."
        }
    }

    public var isAvailableInCurrentBuild: Bool {
        self != .focused
    }

    public var effectiveInBuild: QuietStartMode {
        isAvailableInCurrentBuild ? self : .nonblocking
    }

    public var allowsStartAction: Bool {
        effectiveInBuild != .disabled
    }
}

/// Whether native banner delivery worked for a due reminder (Phase 4 integration fix).
public enum BannerDeliveryState: Sendable, Equatable {
    case available
    case unavailable
}

public enum AlertPresentationPolicy {
    /// Whether the floating widget opens when a reminder is due.
    ///
    /// Alert intensity decides this normally. When a native banner cannot be delivered (unsupported bundle, denied
    /// authorization, or a submission failure), the widget is the only visible surface, so it opens whatever the
    /// intensity. Menu-bar-only and Safe Mode still suppress the widget, as they did before U1.
    public static func opensWidgetWhenDue(settings: AppSettings, banner: BannerDeliveryState) -> Bool {
        guard settings.displayMode != .menuBarOnly, !settings.presentationSafeMode else { return false }
        return settings.alertIntensity.opensWidgetWhenDue || banner == .unavailable
    }
}
