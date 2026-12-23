import Foundation

/// The usable area of one connected display, in points, in global screen coordinates.
/// Plain values so placement can be tested without AppKit.
public struct AlertDisplayArea: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// A card frame in the same global coordinate space as `AlertDisplayArea`.
public struct AlertCardFrame: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Placement for the due-alert window.
///
/// Every connected display receives its own alert card, in the same order as the input.
/// No display is omitted, so a reminder is visible on each screen, as it was before the
/// Phase 2 candidate restricted the alert to the first screen.
public enum AlertPlacementPolicy {
    public static let maximumCardWidth: Double = 760
    public static let maximumCardHeight: Double = 680
    public static let minimumCardWidth: Double = 320
    public static let minimumCardHeight: Double = 360
    public static let edgeInset: Double = 24

    /// Returns one card frame per display, centred within that display's usable area.
    /// Returns an empty array when no displays are connected.
    public static func cardFrames(for displays: [AlertDisplayArea]) -> [AlertCardFrame] {
        displays.map { display in
            let width = min(maximumCardWidth, max(minimumCardWidth, display.width - 2 * edgeInset))
            let height = min(maximumCardHeight, max(minimumCardHeight, display.height - 2 * edgeInset))
            return AlertCardFrame(
                x: display.x + display.width / 2 - width / 2,
                y: display.y + display.height / 2 - height / 2,
                width: width,
                height: height
            )
        }
    }
}
