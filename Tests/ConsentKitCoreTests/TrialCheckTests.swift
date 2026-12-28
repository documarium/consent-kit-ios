import XCTest
@testable import ConsentKitCore

final class TrialCheckTests: XCTestCase {
    private let off: [String: Any] = [
        "FIREBASE_ANALYTICS_COLLECTION_ENABLED": false,
        "FirebaseCrashlyticsCollectionEnabled": false,
        "FacebookAutoLogAppEventsEnabled": false,
        "FacebookAdvertiserIDCollectionEnabled": false,
    ]

    func testEveryServiceSwitchedOffPasses() {
        XCTAssertEqual([], TrialCheck.problems(isInApp: { _ in true }, info: off))
    }

    func testEachMissingFlagIsNamed() {
        for flag in off.keys {
            var info = off
            info[flag] = nil
            let found = TrialCheck.problems(isInApp: { _ in true }, info: info)
            XCTAssertEqual(1, found.count, flag)
            XCTAssertTrue(found.first?.contains(flag) ?? false, flag)
        }
    }

    func testASwitchLeftOnIsAProblem() {
        var info = off
        info["FirebaseCrashlyticsCollectionEnabled"] = true
        XCTAssertEqual(1, TrialCheck.problems(isInApp: { _ in true }, info: info).count)
    }

    func testAServiceThatIsNotInTheAppAsksNothing() {
        XCTAssertEqual([], TrialCheck.problems(isInApp: { _ in false }, info: [:]))
    }
}
