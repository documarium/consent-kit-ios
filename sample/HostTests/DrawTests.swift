import XCTest

@testable import ConsentKit

/// From `showIfNeeded()` to the card laid out is at most 0.30 s on a simulated iPhone.
final class DrawTests: XCTestCase {
    private func wait(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    /// The icon's lines are drawn by hand from these three paths.
    func testTheCaliforniaIconIsTheFilesShape() {
        XCTAssertEqual(CaliforniaIcon.blue, Look.iconPathBlue)
        XCTAssertEqual(CaliforniaIcon.tick, Look.iconPathTick)
        XCTAssertEqual(CaliforniaIcon.cross, Look.iconPathCross)
    }

    private func channels(_ argb: UInt32) -> [Double] {
        [16, 8, 0].map { Double((argb >> $0) & 0xFF) / 255 }
    }

    private func luminance(_ rgb: [Double]) -> Double {
        let linear = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    /// The words on a button are 4.5 to 1 against it, whatever is behind the card.
    func testTheButtonsWordsStandOut() {
        let looks: [(text: UInt32, ground: UInt32, tint: CGFloat, fill: UInt32)] = [
            (Look.textLight, Look.groundLight, Look.tintLight, Look.buttonFillLight),
            (Look.textDark, Look.groundDark, Look.tintDark, Look.buttonFillDark),
        ]
        for look in looks {
            for behind in [0.0, 1.0] {
                let tint = Double(look.tint)
                let card = channels(look.ground).map { $0 * tint + behind * (1 - tint) }
                let alpha = Double(look.fill >> 24) / 255
                let button = zip(channels(look.fill), card).map { $0 * alpha + $1 * (1 - alpha) }
                let a = luminance(channels(look.text))
                let b = luminance(button)
                XCTAssertGreaterThanOrEqual((max(a, b) + 0.05) / (min(a, b) + 0.05), 4.5)
            }
        }
    }

    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("consent-tests", isDirectory: true)

    /// A kit that knows nothing, with no connection.
    private func startAfresh() {
        ConsentKit.reset()
        try? FileManager.default.removeItem(at: folder)
        ConsentKit.start(appKey: "samplesample0000", base: "http://127.0.0.1:1",
                         folder: folder, bundle: .main)
    }

    private func waitForBanner() {
        let from = Date()
        while ConsentKit.currentScreens?.model.banner == nil && Date().timeIntervalSince(from) < 5 {
            wait(0.01)
        }
    }

    /// Never before a choice and never after a no; after a yes to marketing, once.
    func testApplesQuestionComesOnlyAfterAYesToMarketing() throws {
        let real = ConsentKit.askApple
        var asked = 0
        ConsentKit.askApple = { done in
            asked += 1
            done(false)
        }
        defer {
            ConsentKit.askApple = real
            ConsentKit.reset()
        }
        startAfresh()
        ConsentKit.showIfNeeded()
        waitForBanner()
        let screens = try XCTUnwrap(ConsentKit.currentScreens)
        let banner = try XCTUnwrap(screens.model.banner)
        ConsentKit.askAppleTracking()
        XCTAssertEqual(asked, 0, "before any choice")

        screens.choose(banner.drawn, "reject_all", custom: nil, press: nil)
        ConsentKit.askAppleTracking()
        XCTAssertEqual(asked, 0, "after Reject all")

        ConsentKit.openChoices()
        var window = try XCTUnwrap(screens.model.choices)
        screens.choose(window.drawn, "custom",
                       custom: screens.model.granted.with(.analytics, true), press: nil)
        ConsentKit.askAppleTracking()
        XCTAssertEqual(asked, 0, "with marketing off")

        ConsentKit.openChoices()
        window = try XCTUnwrap(screens.model.choices)
        screens.choose(window.drawn, "accept_all", custom: nil, press: nil)
        ConsentKit.askAppleTracking()
        XCTAssertEqual(asked, 1, "after a yes")
    }

    func testTheFirstScreenIsDrawnInTime() {
        var times: [Int] = []
        for _ in 0..<5 {
            startAfresh()
            // Let the ask fail first: with no connection the first screen waits for it.
            wait(1)
            let from = Date()
            ConsentKit.showIfNeeded()
            while (ConsentKit.currentScreens?.model.cardFrame.height ?? 0) < 10
                    && Date().timeIntervalSince(from) < 5 {
                wait(0.005)
            }
            times.append(Int(Date().timeIntervalSince(from) * 1_000))
        }
        ConsentKit.reset()
        times.sort()
        print("ConsentKitTest drawn in \(times) ms")
        XCTAssertLessThanOrEqual(times[2], 300, "median of \(times) ms")
    }
}
