import XCTest
@testable import SpacedOutCore

/// Deterministic tests for which notification authorization states permit banners on macOS.
/// The system-status mapping lives in the app target and is not unit-tested here.
/// Source-level only. These have not been compiled or run in this session.
final class NotificationAuthorizationTests: XCTestCase {
    func test_authorizedPermitsBanners() {
        XCTAssertTrue(NotificationBannerPolicy.permitsBanners(.authorized))
    }

    /// Provisional delivery is quiet on macOS (Notification Center history only), so it must not count.
    func test_provisionalDoesNotPermitBanners() {
        XCTAssertFalse(NotificationBannerPolicy.permitsBanners(.provisional))
    }

    func test_deniedDoesNotPermitBanners() {
        XCTAssertFalse(NotificationBannerPolicy.permitsBanners(.denied))
    }

    func test_notDeterminedDoesNotPermitBanners() {
        XCTAssertFalse(NotificationBannerPolicy.permitsBanners(.notDetermined))
    }

    func test_unknownFutureStateDoesNotPermitBanners() {
        XCTAssertFalse(NotificationBannerPolicy.permitsBanners(.unknown))
    }

    /// Guards against a new state being added without an explicit banner decision.
    func test_onlyAuthorizedPermitsBannersAcrossAllStates() {
        let allStates: [NotificationAuthorizationState] = [.notDetermined, .denied, .authorized, .provisional, .unknown]
        let permitted = allStates.filter { NotificationBannerPolicy.permitsBanners($0) }
        XCTAssertEqual(permitted, [.authorized])
    }
}
