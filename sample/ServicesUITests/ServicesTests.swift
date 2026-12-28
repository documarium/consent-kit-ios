import XCTest

/// With every Info.plist entry in place, a trial copy with the services in it starts.
final class ServicesTests: XCTestCase {
    func testTheAppWithEveryServiceStarts() {
        let app = XCUIApplication()
        app.launchArguments = ["-consentReset", "YES", "-consentBase", "http://127.0.0.1:1"]
        app.launch()
        XCTAssertTrue(app.buttons["accept_all"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.state, .runningForeground)
    }
}
