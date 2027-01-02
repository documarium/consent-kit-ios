import XCTest

/// The walk through the banner on a simulated iPhone, with real taps.
final class BannerUITests: XCTestCase {
    private var app = XCUIApplication()
    private var server: Server?
    /// Nothing listens here: a phone with no connection.
    private let offline = "http://127.0.0.1:1"

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        picture("end")
        app.terminate()
        server?.stop()
        XCUIDevice.shared.appearance = .light
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(answer: String? = nil, _ more: [String] = [],
                        changed: ((inout [String: Any]) -> Void)? = nil) throws {
        var base = offline
        if let name = answer {
            let url = try XCTUnwrap(Bundle(for: BannerUITests.self)
                .url(forResource: name, withExtension: "json"))
            var data = try Data(contentsOf: url)
            if let change = changed {
                var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data)
                    as? [String: Any])
                change(&object)
                data = try JSONSerialization.data(withJSONObject: object)
            }
            let server = try Server(answer: data)
            server.start()
            self.server = server
            base = server.address
        }
        app.launchArguments = ["-consentReset", "YES", "-consentBase", base] + more
        app.launch()
    }

    private func picture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(self.name)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func button(_ id: String) -> XCUIElement {
        app.buttons[id]
    }

    private func appears(_ id: String) -> XCUIElement {
        let element = button(id)
        XCTAssertTrue(element.waitForExistence(timeout: 20), "no \(id)")
        return element
    }

    private func gone(_ id: String) {
        let element = button(id)
        let done = expectation(for: NSPredicate(format: "exists == false"),
                               evaluatedWith: element)
        wait(for: [done], timeout: 10)
    }

    private var allowed: String {
        app.staticTexts["allowed"].label
    }

    /// The words stand inside the screen: they wrap, and never run off its sides.
    private func wordsAreInside(file: StaticString = #filePath, line: UInt = #line) {
        let words = app.textViews["words"].frame
        let screen = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(words.minX, screen.minX, file: file, line: line)
        XCTAssertLessThanOrEqual(words.maxX, screen.maxX, file: file, line: line)
        for link in app.textViews["words"].links.allElementsBoundByIndex {
            XCTAssertGreaterThanOrEqual(link.frame.minX, words.minX, file: file, line: line)
            XCTAssertLessThanOrEqual(link.frame.maxX, words.maxX + 1, file: file, line: line)
        }
    }

    /// Nothing on the screen names who made the banner, or says cookie.
    private func namesNoMaker(file: StaticString = #filePath, line: UInt = #line) {
        let labels: [String] = app.staticTexts.allElementsBoundByIndex.map { $0.label }
        let paragraphs: [String] = app.textViews.allElementsBoundByIndex.map {
            $0.value as? String ?? ""
        }
        let buttons: [String] = app.buttons.allElementsBoundByIndex.map { $0.label }
        for text in (labels + paragraphs + buttons).map({ $0.lowercased() }) {
            XCTAssertFalse(text.contains("documarium"), text, file: file, line: line)
            XCTAssertFalse(text.contains("cookie"), text, file: file, line: line)
        }
    }

    /// Neither answer is made easier than the other: one size. Where the card scrolls, a button
    /// partly out of sight reports less than its height, so only the widths are compared.
    private func sameSize(heights: Bool = true, file: StaticString = #filePath,
                          line: UInt = #line) {
        let no = button("reject_all").frame
        let yes = button("accept_all").frame
        XCTAssertEqual(no.width, yes.width, accuracy: 0.5, file: file, line: line)
        if heights {
            XCTAssertEqual(no.height, yes.height, accuracy: 0.5, file: file, line: line)
            XCTAssertGreaterThanOrEqual(no.height, 44, file: file, line: line)
        }
    }

    func testFirstLaunchOfflineAsksFromTheStartingFile() throws {
        try launch()
        XCTAssertTrue(appears("accept_all").isHittable)
        XCTAssertTrue(button("reject_all").isHittable)
        XCTAssertEqual(allowed, "nothing")
        wordsAreInside()
        sameSize()
        namesNoMaker()
        picture("first")
    }

    func testFirstLaunchOnlineShowsTheNoticeOurAnswerAsksFor() throws {
        try launch(answer: "answer-us")
        XCTAssertTrue(appears("notice_ok").isHittable)
        XCTAssertFalse(button("accept_all").exists)
        wordsAreInside()
        namesNoMaker()
        picture("notice")
        button("notice_ok").tap()
        gone("notice_ok")
    }

    func testAcceptAllAllows() throws {
        try launch(answer: "answer-eu")
        appears("accept_all").tap()
        gone("accept_all")
        XCTAssertTrue(allowed.contains("marketing"), allowed)
        XCTAssertTrue(allowed.contains("analytics"), allowed)
    }

    func testRejectAllAllowsNothing() throws {
        try launch(answer: "answer-eu")
        appears("reject_all").tap()
        gone("reject_all")
        XCTAssertEqual(allowed, "nothing")
    }

    func testTheAppBehindStaysUsable() throws {
        try launch()
        _ = appears("accept_all")
        app.buttons["privacy-choices-row"].tap()
        XCTAssertTrue(appears("save").isHittable)
    }

    func testTheChoicesWindowClosesAndSaveKeepsOneSwitch() throws {
        try launch()
        _ = appears("accept_all")
        // The settings link inside the sentence.
        app.textViews["words"].links.firstMatch.tap()
        _ = appears("save")
        sameSize()
        namesNoMaker()
        picture("choices")
        button("close").tap()
        gone("save")
        XCTAssertTrue(appears("accept_all").exists)

        app.textViews["words"].links.firstMatch.tap()
        let analytics = app.switches.matching(NSPredicate(
            format: "identifier == %@ OR label == %@",
            "switch-analytics", "Measuring how the app is used")).firstMatch
        XCTAssertTrue(analytics.waitForExistence(timeout: 10))
        XCTAssertEqual(analytics.value as? String, "0")
        analytics.tap()
        XCTAssertEqual(analytics.value as? String, "1")
        if !button("save").isHittable { app.swipeUp() }
        button("save").tap()
        gone("save")
        XCTAssertEqual(allowed, "analytics")
    }

    func testTheLargestTextInDarkKeepsEveryChoiceInReach() throws {
        XCUIDevice.shared.appearance = .dark
        try launch(answer: "answer-eu", [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        _ = appears("accept_all")
        wordsAreInside()
        sameSize(heights: false)
        picture("largest")
        for id in ["reject_all", "accept_all"] {
            var tries = 0
            while !button(id).isHittable && tries < 8 {
                app.swipeUp()
                tries += 1
            }
            XCTAssertTrue(button(id).isHittable, id)
        }
        button("accept_all").tap()
        gone("accept_all")
    }

    /// Sideways there is more card than screen: the choices stay at its foot.
    func testSidewaysEveryChoiceStaysInView() throws {
        try launch(answer: "answer-eu")
        _ = appears("accept_all")
        XCUIDevice.shared.orientation = .landscapeLeft
        picture("first-sideways")
        XCTAssertTrue(button("accept_all").isHittable)
        XCTAssertTrue(button("reject_all").isHittable)
        app.textViews["words"].links.firstMatch.tap()
        _ = appears("save")
        picture("choices-sideways")
        for id in ["reject_all", "save", "accept_all"] {
            XCTAssertTrue(button(id).isHittable, id)
            XCTAssertGreaterThanOrEqual(button(id).frame.height, 44, id)
        }
        app.swipeUp()
        app.swipeUp()
        app.swipeUp()
        picture("choices-sideways-end")
        // By its frame: sideways, the link gives no point to press.
        let policy = app.descendants(matching: .any).matching(identifier: "policy").firstMatch
        XCTAssertTrue(policy.exists, "no policy link")
        // Below the choices, and clear of the card's foot.
        let screen = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(policy.frame.minY, button("reject_all").frame.maxY,
                                    "policy at the end: \(policy.frame)")
        XCTAssertLessThanOrEqual(policy.frame.maxY, screen.maxY - 40,
                                 "policy at the end: \(policy.frame)")
        button("reject_all").tap()
        gone("reject_all")
        XCTAssertEqual(allowed, "nothing")
    }

    /// The first screen at the largest text shows its choices without a scroll.
    func testTheLargestTextShowsTheChoicesAtOnce() throws {
        try launch(answer: "answer-eu", [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        _ = appears("accept_all")
        picture("largest-first")
        XCTAssertTrue(button("reject_all").isHittable)
        XCTAssertTrue(button("accept_all").isHittable)
        sameSize()
        // At the end of the words the choices still work.
        for _ in 0..<4 { app.swipeUp() }
        picture("largest-first-end")
        button("accept_all").tap()
        gone("accept_all")
        XCTAssertEqual(allowed, "analytics, marketing")
    }

    /// In Europe the first screen says how many companies would receive data.
    func testTheFirstScreenSaysWhoWouldReceiveData() throws {
        try launch(answer: "answer-eu")
        _ = appears("accept_all")
        let words = app.textViews["words"].value as? String ?? ""
        XCTAssertTrue(words.contains("Two companies would receive personal data."), words)
        XCTAssertTrue(words.contains("outside the European Economic Area"), words)
        picture("sentences-europe")
    }

    /// In California the choices say what Do Not Sell or Share is for, above the button.
    func testTheChoicesSayWhatDoNotSellIsFor() throws {
        try launch(answer: "answer-us")
        appears("notice_ok").tap()
        gone("notice_ok")
        app.buttons["privacy-choices-row"].tap()
        _ = appears("save")
        let right = app.staticTexts["do-not-sell-right"]
        XCTAssertTrue(right.exists)
        XCTAssertTrue(right.label.contains("company behind an app"), right.label)
        // Room between the sentence under the button and the line above the first switch.
        let limit = app.textViews["limit"]
        XCTAssertTrue(limit.waitForExistence(timeout: 10))
        let first = app.switches["switch-analytics"]
        XCTAssertGreaterThanOrEqual(first.frame.minY - limit.frame.maxY, 10)
        picture("sentences-california")
    }

    /// Where the answer says so, the companies are followed by where else data may go.
    func testTheChoicesSayDataMayGoToOtherCountries() throws {
        try launch(answer: "answer-eu") { (answer: inout [String: Any]) in
            var rule = answer["rule"] as? [String: Any] ?? [:]
            rule["id"] = "ch-opt-in"
            rule["texts"] = "default"
            answer["rule"] = rule
            answer["elsewhere"] = true
        }
        _ = appears("accept_all")
        app.buttons["privacy-choices-row"].tap()
        _ = appears("save")
        let companies = app.textViews["recipients"]
        XCTAssertTrue(companies.waitForExistence(timeout: 10))
        let words = companies.value as? String ?? ""
        XCTAssertTrue(words.contains("processed in other countries"), words)
        app.swipeUp()
        app.swipeUp()
        picture("sentences-switzerland")
    }

    /// In Europe the choices say under each tracking switch what data its tools use.
    func testTheChoicesSayWhatDataToolsUse() throws {
        try launch(answer: "answer-eu")
        _ = appears("accept_all")
        app.buttons["privacy-choices-row"].tap()
        _ = appears("save")
        let uses = app.staticTexts["uses-analytics"]
        XCTAssertTrue(uses.waitForExistence(timeout: 10))
        XCTAssertTrue(uses.label.contains("the screens you open"), uses.label)
        XCTAssertTrue(app.staticTexts["uses-marketing"].exists)
        picture("sentences-uses")
    }

    /// In Québec the choices say how long a choice is kept.
    func testTheChoicesSayHowLongAChoiceIsKept() throws {
        try launch(answer: "answer-eu") { (answer: inout [String: Any]) in
            var rule = answer["rule"] as? [String: Any] ?? [:]
            rule["id"] = "ca-qc-opt-in"
            rule["texts"] = "ca-qc"
            answer["rule"] = rule
        }
        _ = appears("accept_all")
        app.buttons["privacy-choices-row"].tap()
        _ = appears("save")
        let intro = app.staticTexts["intro"]
        XCTAssertTrue(intro.waitForExistence(timeout: 10))
        XCTAssertTrue(intro.label.contains("kept for about six months"), intro.label)
        let profiles = app.staticTexts["profiles"]
        XCTAssertTrue(profiles.exists)
        XCTAssertTrue(profiles.label.contains("build a profile of you"), profiles.label)
        picture("sentences-quebec")
    }

    /// A switch behind the held choices can be scrolled clear of them, and its tap presses none.
    func testSidewaysASwitchBehindTheChoicesCanBeReached() throws {
        try launch(answer: "answer-eu")
        _ = appears("accept_all")
        XCUIDevice.shared.orientation = .landscapeLeft
        app.textViews["words"].links.firstMatch.tap()
        _ = appears("save")
        let marketing = app.switches.matching(NSPredicate(
            format: "identifier == %@ OR label == %@",
            "switch-marketing", "Personalised advertising")).firstMatch
        XCTAssertTrue(marketing.waitForExistence(timeout: 10))
        picture("choices-sideways-switch-before")
        print("ConsentKitTest covered: switch \(marketing.frame), "
            + "reject \(button("reject_all").frame)")
        for _ in 0..<3 where marketing.frame.maxY > button("reject_all").frame.minY {
            app.swipeUp(velocity: .slow)
        }
        picture("choices-sideways-switch-clear")
        XCTAssertLessThanOrEqual(marketing.frame.maxY, button("reject_all").frame.minY,
                                 "the switch stays behind the choices")
        // Scrolled clear first, as a person would: the held choices take the touches over them.
        marketing.tap()
        picture("choices-sideways-switch")
        XCTAssertTrue(button("save").exists, "a choice was pressed")
        XCTAssertEqual(marketing.value as? String, "1")
        print("ConsentKitTest cleared: switch \(marketing.frame), "
            + "reject \(button("reject_all").frame)")
    }

    /// The choices window's policy link, at the phone's usual text size and at the largest.
    func testTheChoicesWindowsPolicyLinkGrowsWithTheText() throws {
        // Whichever element carries the name: an earlier run read it as a link, not a text view.
        let link = app.descendants(matching: .any).matching(identifier: "policy").firstMatch

        try launch(answer: "answer-eu")
        _ = appears("accept_all")
        app.buttons["privacy-choices-row"].tap()
        _ = appears("save")
        XCTAssertTrue(link.waitForExistence(timeout: 10), "no policy link")
        let usual = link.frame

        app.terminate()
        server?.stop()
        try launch(answer: "answer-eu", [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        // The first screen is answered first: at this size it covers the app's own row.
        _ = appears("reject_all")
        var tries = 0
        while !button("reject_all").isHittable && tries < 8 {
            app.swipeUp()
            tries += 1
        }
        button("reject_all").tap()
        gone("reject_all")
        let row = app.buttons["privacy-choices-row"]
        tries = 0
        while !(row.exists && row.isHittable) && tries < 8 {
            app.swipeUp()
            tries += 1
        }
        row.tap()
        _ = appears("save")
        picture("choices-largest")
        let analytics = app.switches["switch-analytics"]
        if analytics.exists {
            print("ConsentKitTest switch: \(analytics.frame)")
        }

        // To the foot of the window, where the link stands.
        XCTAssertTrue(link.waitForExistence(timeout: 10), "no policy link")
        var last = CGRect.zero
        for _ in 0..<30 {
            let now = link.frame
            if link.isHittable && now == last { break }
            last = now
            app.swipeUp()
        }
        picture("choices-largest-foot")
        let large = link.frame
        print("ConsentKitTest link: usual \(usual), largest \(large)")
        XCTAssertTrue(link.isHittable, "the link is out of reach")
        XCTAssertGreaterThan(large.height, usual.height * 2,
                             "usual \(usual), largest \(large)")
    }

    /// No right-to-left language is among the words yet, so an Arabic phone reads English.
    func testAnArabicPhoneShowsTheBanner() throws {
        try launch(answer: "answer-eu", ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_EG"])
        XCTAssertTrue(appears("accept_all").isHittable)
        XCTAssertTrue(button("reject_all").isHittable)
        picture("arabic")
    }

    func testTheSystemsAccessibilityAuditPasses() throws {
        // Over an empty screen, so that what the audit reads is ours.
        try launch(answer: "answer-eu", ["-consentBlank", "YES"])
        _ = appears("accept_all")
        picture("audit-first")
        // Both screens are read before anything fails, so that one run lists every finding.
        var found = try audit("first screen")
        app.textViews["words"].links.firstMatch.tap()
        _ = appears("save")
        picture("choices")
        found += try audit("choices")
        let list = found.joined(separator: "\n")
        let attachment = XCTAttachment(string: list)
        attachment.name = "audit-findings"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(found.isEmpty, list)
    }

    private func audit(_ screen: String) throws -> [String] {
        var found: [String] = []
        try app.performAccessibilityAudit { issue in
            let element = issue.element
            // The audit reads a button's outline with its words; DrawTests holds the words to
            // 4.5 to 1.
            if issue.auditType == .contrast && element?.elementType == .button { return true }
            // A link inside a sentence is as tall as its line. The choices window's policy link
            // stands alone and passes here too: the screen reader is told one line, while a touch
            // has 44 points, the room above and below the words included.
            if issue.auditType == .hitRegion && element?.elementType == .link { return true }
            // Which element, and where on the screen's picture: a label alone does not say.
            let place = element.map {
                "type \($0.elementType.rawValue), id '\($0.identifier)', frame \($0.frame)"
            } ?? "no element"
            let finding = "\(screen): \(issue.compactDescription): \(element?.label ?? "") "
                + "[\(place)] \(issue.detailedDescription)"
            // Printed at once, so that a later failure cannot lose it.
            print("ConsentKitTest audit: \(finding)")
            found.append(finding)
            return true
        }
        return found
    }
}
