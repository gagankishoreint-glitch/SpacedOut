import XCTest
@testable import SpacedOutCore

/// Deterministic placement tests for the due-alert window (multi-display regression).
/// Source-level only. These have not been compiled or run in this session.
final class AlertPlacementTests: XCTestCase {
    private let tolerance = 0.001

    private func assertInside(_ card: AlertCardFrame, _ display: AlertDisplayArea, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(card.x, display.x - tolerance, file: file, line: line)
        XCTAssertGreaterThanOrEqual(card.y, display.y - tolerance, file: file, line: line)
        XCTAssertLessThanOrEqual(card.x + card.width, display.x + display.width + tolerance, file: file, line: line)
        XCTAssertLessThanOrEqual(card.y + card.height, display.y + display.height + tolerance, file: file, line: line)
    }

    func test_noConnectedDisplays_producesNoCards() {
        XCTAssertEqual(AlertPlacementPolicy.cardFrames(for: []), [])
    }

    func test_singleDisplay_getsOneCentredCardWithinSizeLimits() throws {
        let display = AlertDisplayArea(x: 0, y: 0, width: 1440, height: 900)
        let cards = AlertPlacementPolicy.cardFrames(for: [display])

        XCTAssertEqual(cards.count, 1)
        let card = try XCTUnwrap(cards.first)
        XCTAssertEqual(card.width, 760, accuracy: tolerance)
        XCTAssertEqual(card.height, 680, accuracy: tolerance)
        XCTAssertEqual(card.x, 340, accuracy: tolerance)
        XCTAssertEqual(card.y, 110, accuracy: tolerance)
        assertInside(card, display)
    }

    /// Regression: the Phase 2 candidate used `NSScreen.screens.prefix(1)`, so a second display got no alert.
    func test_secondaryDisplay_receivesItsOwnCardAndIsNotOmitted() throws {
        let primary = AlertDisplayArea(x: 0, y: 0, width: 1440, height: 900)
        let secondary = AlertDisplayArea(x: 1440, y: 0, width: 1920, height: 1080)
        let cards = AlertPlacementPolicy.cardFrames(for: [primary, secondary])

        XCTAssertEqual(cards.count, 2)
        let second = try XCTUnwrap(cards.last)
        XCTAssertEqual(second.x, 2020, accuracy: tolerance)
        XCTAssertEqual(second.y, 200, accuracy: tolerance)
        assertInside(second, secondary)
        assertInside(cards[0], primary)
    }

    func test_displayToTheLeftWithNegativeOrigin_receivesCardInsideItsArea() throws {
        let left = AlertDisplayArea(x: -1920, y: 0, width: 1920, height: 1080)
        let primary = AlertDisplayArea(x: 0, y: 0, width: 1440, height: 900)
        let cards = AlertPlacementPolicy.cardFrames(for: [left, primary])

        XCTAssertEqual(cards.count, 2)
        XCTAssertEqual(try XCTUnwrap(cards.first).x, -1340, accuracy: tolerance)
        assertInside(cards[0], left)
        assertInside(cards[1], primary)
    }

    func test_displayAboveWithNegativeY_receivesCardInsideItsArea() {
        let below = AlertDisplayArea(x: 0, y: 0, width: 1440, height: 900)
        let above = AlertDisplayArea(x: 0, y: -1080, width: 1920, height: 1080)
        let cards = AlertPlacementPolicy.cardFrames(for: [below, above])

        XCTAssertEqual(cards.count, 2)
        assertInside(cards[0], below)
        assertInside(cards[1], above)
    }

    func test_threeDisplays_preserveOrderAndCountAndEachCardStaysOnItsDisplay() {
        let displays = [
            AlertDisplayArea(x: 0, y: 0, width: 1440, height: 900),
            AlertDisplayArea(x: 1440, y: 0, width: 2560, height: 1440),
            AlertDisplayArea(x: -1920, y: 0, width: 1920, height: 1080),
        ]
        let cards = AlertPlacementPolicy.cardFrames(for: displays)

        XCTAssertEqual(cards.count, displays.count)
        for (card, display) in zip(cards, displays) {
            assertInside(card, display)
        }
    }

    func test_smallAndMidSizedDisplays_clampToScaledDimensions() throws {
        let mid = try XCTUnwrap(AlertPlacementPolicy.cardFrames(for: [AlertDisplayArea(x: 0, y: 0, width: 1000, height: 800)]).first)
        XCTAssertEqual(mid.width, 760, accuracy: tolerance)
        XCTAssertEqual(mid.height, 680, accuracy: tolerance)

        let compact = try XCTUnwrap(AlertPlacementPolicy.cardFrames(for: [AlertDisplayArea(x: 0, y: 0, width: 600, height: 500)]).first)
        XCTAssertEqual(compact.width, 552, accuracy: tolerance)
        XCTAssertEqual(compact.height, 452, accuracy: tolerance)
    }

    func test_placementIsDeterministicForTheSameLayout() {
        let layout = [
            AlertDisplayArea(x: 0, y: 0, width: 1440, height: 900),
            AlertDisplayArea(x: 1440, y: 0, width: 1920, height: 1080),
        ]
        XCTAssertEqual(AlertPlacementPolicy.cardFrames(for: layout), AlertPlacementPolicy.cardFrames(for: layout))
    }
}
