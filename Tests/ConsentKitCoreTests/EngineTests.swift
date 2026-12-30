import Foundation
import XCTest
@testable import ConsentKitCore

private let hour: Int64 = 3_600_000
private let key = "app0key1app0key1"
private let appWords = Files.text("parity/app-words.json")

private func answer(_ name: String) -> String { Files.resource(name + ".json") }

private func changed(_ text: String, _ path: String, _ value: JSON?) -> String {
    var o = JSON.parse(text)!.object!
    if path.hasPrefix("config.") {
        var c = o["config"]!.object!
        c[String(path.dropFirst(7))] = value
        o["config"] = .object(c)
    } else {
        o[path] = value
    }
    return JSON.object(o).text
}

/// A phone whose clock and connection the test turns.
private final class Phone: EngineHost {
    var now: Int64 = 1_798_365_600_000
    var state: String?
    var startingFile: String?
    var trialCopy = false
    var online = true
    var answerText = answer("answer-eu")
    var postStatus = 204
    /// A record holding this is answered as malformed.
    var refuses: String?
    /// Records sent under this key are answered as not found.
    var gone: String?
    var ids = 0
    var gets: [String] = []
    var posts: [String] = []
    var paths: [String] = []
    var logs: [String] = []
    /// Requests not yet answered, when the test holds them.
    var hold = false
    var held: [() -> Void] = []
    private var timers: [(at: Int64, run: () -> Void)] = []

    func load() -> String? { state }
    func save(_ s: String) { state = s }

    func get(_ path: String, _ response: @escaping (Int, String?) -> Void) {
        gets.append(path)
        reply { response(self.online ? 200 : 0, self.online ? self.answerText : nil) }
    }

    func post(_ path: String, _ json: String, _ response: @escaping (Int) -> Void) {
        paths.append(path)
        posts.append(json)
        let notFound = gone.map { path.hasSuffix($0) } == true
        let status = notFound ? 404 : refuses.map { json.contains($0) } == true ? 400 : postStatus
        reply { response(self.online ? status : 0) }
    }

    private func reply(_ run: @escaping () -> Void) {
        if hold { held.append(run) } else { run() }
    }

    func after(_ millis: Int64, _ run: @escaping () -> Void) {
        timers.append((now + millis, run))
    }

    /// Moves the clock and runs what falls due, in time order.
    func pass(_ millis: Int64) {
        let end = now + millis
        while let next = timers.indices.filter({ timers[$0].at <= end })
            .min(by: { timers[$0].at < timers[$1].at }) {
            let t = timers.remove(at: next)
            now = t.at
            t.run()
        }
        now = end
    }

    func newId() -> String {
        ids += 1
        return "00000000-0000-4000-8000-" + String(format: "%012d", ids)
    }

    var languages: [String] { ["en-GB"] }
    var appVersion: String? { "2.4.0" }
    func log(_ message: String) { logs.append(message) }
}

/// Keeps what it was given to show.
private final class Screen: Presenter {
    var banners: [Banner] = []
    var windows: [ChoicesWindow] = []
    var up = false

    var isShowing: Bool { up }

    func show(_ banner: Banner) -> Bool {
        banners.append(banner)
        up = true
        return true
    }

    func show(_ window: ChoicesWindow) { windows.append(window) }

    var last: Banner { banners.last! }
}

/// The kit's behaviour over time: asking, showing, offline, the queue and what is kept.
final class EngineTests: XCTestCase {
    private func engine(_ phone: Phone, _ appKey: String = key) -> Engine {
        Engine(host: phone, parity: Files.parity, appWords: appWords, appKey: appKey,
               kitVersion: "0.1.0", parityHash: String(repeating: "a", count: 64),
               platform: "ios")!
    }

    private func started(_ phone: Phone) -> Engine {
        let e = engine(phone)
        e.start()
        return e
    }

    private func allowed(_ e: Engine) -> Set<Purpose> {
        Set(Purpose.allCases.filter { e.isAllowed($0) })
    }

    private func press(_ e: Engine, _ s: Screen, _ action: String) {
        s.up = false
        e.choose(s.last.drawn, action)
    }

    private func body(_ text: String) -> JSON { JSON.parse(text)! }

    func testNothingIsAllowedBeforeAYesAndAYesIsKeptAndSent() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        XCTAssertEqual([], allowed(e))
        e.showIfNeeded(s)
        XCTAssertEqual(.first, s.last.kind)
        XCTAssertEqual([], allowed(e))
        XCTAssertEqual(1, phone.gets.count)
        XCTAssertNotNil(phone.gets[0].range(
            of: "^/k/\(key)\\.json\\?w=[0-9a-f]{64}&l=en$", options: .regularExpression))

        press(e, s, "accept_all")
        XCTAssertEqual([.analytics, .marketing], allowed(e))
        XCTAssertEqual("/a/" + key, phone.paths[0])
        let r = body(phone.posts[0])
        XCTAssertEqual(
            ["v", "eventId", "consentId", "action", "choices", "chosenAt", "platform", "sentBy",
             "language", "shownRule", "ruleFrom", "ruleTableVersion", "configVersion",
             "policyCopy", "parityHash", "wordsHash", "kitVersion", "build", "appVersion"].sorted(),
            r.object!.keys.sorted())
        XCTAssertEqual("accept_all", r["action"]?.string)
        XCTAssertEqual("ios", r["platform"]?.string)
        XCTAssertEqual("eu-opt-in", r["shownRule"]?.string)
        XCTAssertEqual("answer", r["ruleFrom"]?.string)
        XCTAssertEqual("release", r["build"]?.string)
        XCTAssertEqual(7, r["configVersion"]?.int)
        XCTAssertEqual(3, r["policyCopy"]?.int)
        XCTAssertLessThanOrEqual(phone.posts[0].utf8.count, 2048)
        XCTAssertEqual(0, e.waitingRecords)

        // A new launch knows the choice and asks nothing.
        let again = started(phone)
        XCTAssertEqual([.analytics, .marketing], allowed(again))
        let s2 = Screen()
        again.showIfNeeded(s2)
        XCTAssertTrue(s2.banners.isEmpty)
        XCTAssertEqual(1, phone.gets.count)
    }

    func testTheListenerHearsNowAndAfterEveryChange() {
        let phone = Phone()
        let e = started(phone)
        var heard: [Set<Purpose>] = []
        e.onChange { heard.append($0) }
        XCTAssertEqual([[]], heard)
        let s = Screen()
        e.showIfNeeded(s)
        press(e, s, "accept_all")
        XCTAssertEqual([.analytics, .marketing], heard[1])
        e.openChoices(s)
        e.choose(s.windows[0].drawn, "reject_all")
        XCTAssertEqual([], heard.last!)
        XCTAssertEqual("reject_all", body(phone.posts[1])["action"]?.string)
    }

    func testFirstLaunchOfflineWithoutAStartingFileShowsAndAllowsNothing() {
        let phone = Phone()
        phone.online = false
        phone.trialCopy = true
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.pass(10_000)
        XCTAssertTrue(s.banners.isEmpty)
        XCTAssertEqual([], allowed(e))
        XCTAssertTrue(phone.logs[0].contains("starting file"))
        // Once an answer comes, the wish to show is kept.
        phone.online = true
        phone.pass(2 * hour)
        XCTAssertEqual(1, s.banners.count)
    }

    func testFirstLaunchOfflineDrawsTheStartingFileUnderTheStrictRule() {
        let phone = Phone()
        phone.online = false
        phone.startingFile = changed(answer("answer-us"), "rule", nil)
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        XCTAssertEqual(.first, s.last.kind)
        XCTAssertEqual("default-opt-in", s.last.drawn.rule.id)
        XCTAssertEqual([], allowed(e))
        press(e, s, "accept_all")
        XCTAssertEqual(1, e.waitingRecords)
        phone.online = true
        phone.pass(61_000)
        XCTAssertEqual(0, e.waitingRecords)
        let r = body(phone.posts.last!)
        XCTAssertEqual("default", r["ruleFrom"]?.string)
        XCTAssertEqual("default-opt-in", r["shownRule"]?.string)
    }

    func testTheFirstScreenWaitsTwoSecondsForTheAnswer() {
        let phone = Phone()
        phone.hold = true
        phone.startingFile = changed(answer("answer-eu"), "rule", nil)
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.pass(1_900)
        XCTAssertTrue(s.banners.isEmpty)
        phone.pass(200)
        XCTAssertEqual("default-opt-in", s.last.drawn.rule.id)
        // An answer arriving afterwards changes nothing on screen.
        phone.held.removeFirst()()
        XCTAssertEqual(1, s.banners.count)
    }

    /// The phone says the app came to the front just after the first screen asks to be shown.
    func testComingToTheFrontDoesNotCutTheWaitShort() {
        let phone = Phone()
        phone.hold = true
        phone.answerText = answer("answer-us")
        phone.startingFile = changed(answer("answer-us"), "rule", nil)
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.pass(50)
        e.foreground()
        XCTAssertTrue(s.banners.isEmpty)
        phone.held.removeFirst()()
        XCTAssertEqual(.notice, s.last.kind)
        XCTAssertEqual(1, s.banners.count)
    }

    /// Where a notice allows marketing before any press, Apple's question still waits for one.
    func testApplesQuestionWaitsForAChoice() {
        let phone = Phone()
        phone.answerText = answer("answer-us")
        let e = started(phone)
        let s = Screen()
        XCTAssertTrue(e.isAllowed(.marketing))
        XCTAssertFalse(e.mayAskTracking)
        e.showIfNeeded(s)
        press(e, s, "notice_ok")
        XCTAssertTrue(e.mayAskTracking)
        phone.pass(400 * 24 * hour)
        XCTAssertFalse(e.mayAskTracking)

        let strict = Phone()
        let yes = started(strict)
        let asked = Screen()
        yes.showIfNeeded(asked)
        press(yes, asked, "reject_all")
        XCTAssertFalse(yes.mayAskTracking)
    }

    func testAsksOnceADay() {
        let phone = Phone()
        let e = started(phone)
        for _ in 0..<5 { e.foreground() }
        phone.pass(23 * hour)
        e.foreground()
        XCTAssertEqual(1, phone.gets.count)
        phone.pass(hour)
        e.foreground()
        XCTAssertEqual(2, phone.gets.count)
    }

    func testAfterAFailureThreeMoreTriesThenNotUntilTomorrow() {
        let phone = Phone()
        phone.online = false
        let e = started(phone)
        phone.pass(59_000)
        XCTAssertEqual(1, phone.gets.count)
        phone.pass(1_000)
        XCTAssertEqual(2, phone.gets.count)
        phone.pass(10 * 60_000)
        XCTAssertEqual(3, phone.gets.count)
        phone.pass(hour)
        XCTAssertEqual(4, phone.gets.count)
        phone.pass(5 * hour)
        e.foreground()
        e.foreground()
        XCTAssertEqual(4, phone.gets.count)
        phone.pass(19 * hour)
        e.foreground()
        XCTAssertEqual(5, phone.gets.count)
    }

    func testAnOlderVersionIsRefusedAndABadAnswerKeepsTheLastGoodOne() {
        let phone = Phone()
        let e = started(phone)
        let good = phone.answerText
        for bad in [changed(good, "config.configVersion", .number(6)), "{\"status\":\"on\"}",
                    "<html>", changed(good, "config.purposes", .string("all"))] {
            phone.answerText = bad
            phone.pass(25 * hour)
            e.foreground()
        }
        let s = Screen()
        e.showIfNeeded(s)
        XCTAssertEqual(7, s.last.drawn.config.configVersion)
    }

    func testOffShowsNothingAllowsNothingEvenWithAChoiceKept() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        press(e, s, "accept_all")
        phone.answerText = "{\"status\":\"off\"}"
        phone.pass(25 * hour)
        e.foreground()
        XCTAssertEqual([], allowed(e))
        let s2 = Screen()
        e.showIfNeeded(s2)
        e.openChoices(s2)
        XCTAssertTrue(s2.banners.isEmpty)
        XCTAssertTrue(s2.windows.isEmpty)
    }

    func testATestBannerShowsOnlyInATrialCopyUnderTheStrictRule() {
        let release = Phone()
        release.answerText = changed(answer("answer-us"), "status", .string("test"))
        let e = started(release)
        let s = Screen()
        e.showIfNeeded(s)
        XCTAssertTrue(s.banners.isEmpty)
        XCTAssertEqual([], allowed(e))
        XCTAssertTrue(release.posts.isEmpty)

        let trial = Phone()
        trial.answerText = release.answerText
        trial.trialCopy = true
        let t = started(trial)
        let s2 = Screen()
        t.showIfNeeded(s2)
        XCTAssertEqual("default-opt-in", s2.last.drawn.rule.id)
        press(t, s2, "accept_all")
        XCTAssertEqual("debug", body(trial.posts[0])["build"]?.string)
    }

    func testANoticeOkSendsNoRecordAndIsNotAskedAgain() {
        let phone = Phone()
        phone.answerText = answer("answer-us")
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        XCTAssertEqual(.notice, s.last.kind)
        press(e, s, "notice_ok")
        XCTAssertTrue(phone.posts.isEmpty)
        let s2 = Screen()
        e.showIfNeeded(s2)
        XCTAssertTrue(s2.banners.isEmpty)
    }

    func testARecordThatDoesNotArriveIsTriedAgainThenAtEachLaunch() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.online = false
        press(e, s, "accept_all")
        phone.pass(60_000)
        phone.pass(10 * 60_000)
        phone.pass(hour)
        XCTAssertEqual(4, phone.posts.count)
        phone.pass(10 * hour)
        XCTAssertEqual(4, phone.posts.count)
        phone.online = true
        let again = started(phone)
        XCTAssertEqual(0, again.waitingRecords)
        XCTAssertEqual(5, phone.posts.count)
        XCTAssertEqual(phone.posts[0], phone.posts[4])
    }

    func testARecordOurAddressRefusesIsGivenUpAfterFive() {
        let phone = Phone()
        var e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.postStatus = 400
        press(e, s, "accept_all")
        for _ in 0..<3 {
            phone.pass(25 * hour)
            e = started(phone)
        }
        XCTAssertEqual(1, e.waitingRecords)
        phone.pass(25 * hour)
        e = started(phone)
        XCTAssertEqual(0, e.waitingRecords)
    }

    func testManyRefusalsInOneDayCountOnceSoANoIsNotLostInSeconds() {
        let phone = Phone()
        var e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.postStatus = 400
        press(e, s, "reject_all")
        for _ in 0..<20 { e.foreground() }
        for _ in 0..<20 { e = started(phone) }
        XCTAssertEqual(1, e.waitingRecords)
    }

    func testARefusedYesDoesNotHoldUpALaterNo() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.refuses = "accept_all"
        press(e, s, "accept_all")
        XCTAssertEqual(1, e.waitingRecords)
        e.openChoices(s)
        e.choose(s.windows.last!.drawn, "reject_all")
        XCTAssertEqual(0, e.waitingRecords)
        XCTAssertTrue(phone.posts.last!.contains("reject_all"))
    }

    func testComingToTheFrontOftenLeavesOneTimerForSending() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.online = false
        press(e, s, "accept_all")
        for _ in 0..<10 { e.foreground() }
        let before = phone.posts.count
        phone.pass(60_000)
        XCTAssertEqual(before + 1, phone.posts.count)
    }

    func testComingToTheFrontDoesNotBringTheNextAskForward() {
        let phone = Phone()
        phone.online = false
        let e = started(phone)
        for _ in 0..<10 { e.foreground() }
        XCTAssertEqual(1, phone.gets.count)
        phone.pass(60_000)
        XCTAssertEqual(2, phone.gets.count)
    }

    func testAStartingFileThatSaysOffDoesNotDropTheWishToShow() {
        let phone = Phone()
        phone.hold = true
        phone.startingFile = changed(answer("answer-eu"), "status", .string("off"))
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.pass(2_100)
        XCTAssertTrue(s.banners.isEmpty)
        phone.held.removeFirst()()
        XCTAssertEqual(1, s.banners.count)
    }

    func testARemovedListenerIsNotCalledAgain() {
        let phone = Phone()
        let e = started(phone)
        var told = 0
        e.onChange { _ in told += 1 }.stop()
        let s = Screen()
        e.showIfNeeded(s)
        press(e, s, "accept_all")
        XCTAssertEqual(1, told)
    }

    func testAListenerThatStopsInItsFirstCallIsNotCalledAgain() {
        let phone = Phone()
        let e = started(phone)
        var told = 0
        var listening: Listening?
        listening = Listening { _ in
            told += 1
            listening?.stop()
        }
        e.onChange(listening!)
        let s = Screen()
        e.showIfNeeded(s)
        press(e, s, "accept_all")
        XCTAssertEqual(1, told)
    }

    func testAListenerStoppedByAnotherIsNotCalledInTheSameRound() {
        let phone = Phone()
        let e = started(phone)
        var told = 0
        var second: Listening?
        e.onChange { allowed in
            if !allowed.isEmpty { second?.stop() }
        }
        second = e.onChange { _ in told += 1 }
        let s = Screen()
        e.showIfNeeded(s)
        press(e, s, "accept_all")
        XCTAssertEqual(1, told)
    }

    func testTheQueueHoldsFiftyDroppingAYesBeforeANo() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.online = false
        let d = s.last.drawn
        e.choose(d, "reject_all")
        for _ in 0..<70 { e.choose(d, "accept_all") }
        e.choose(d, "reject_all")
        XCTAssertEqual(50, e.waitingRecords)
        phone.online = true
        phone.posts.removeAll()
        e.foreground()
        XCTAssertEqual("reject_all", body(phone.posts.first!)["action"]?.string)
        XCTAssertEqual("reject_all", body(phone.posts.last!)["action"]?.string)
        XCTAssertEqual(0, e.waitingRecords)
    }

    func testAnotherAppKeyIsAnotherBanner() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        press(e, s, "accept_all")
        let other = engine(phone, "zzzz0000zzzz0000")
        phone.online = false
        other.start()
        XCTAssertEqual([], allowed(other))
    }

    func testAnOldKeyOurAddressDoesNotKnowHoldsUpNothingAndItsRecordIsKept() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        phone.online = false
        press(e, s, "reject_all")

        // The app now has a new key, and the old one is turned off.
        phone.online = true
        phone.gone = key
        let other = engine(phone, "zzzz0000zzzz0000")
        other.start()
        let second = Screen()
        other.showIfNeeded(second)
        phone.paths.removeAll()
        press(other, second, "accept_all")
        XCTAssertEqual("/a/zzzz0000zzzz0000", phone.paths.last)
        XCTAssertEqual(1, other.waitingRecords)

        // Not asked again today; asked the next day; sent once the old key works again.
        phone.paths.removeAll()
        other.foreground()
        XCTAssertFalse(phone.paths.contains("/a/\(key)"))
        phone.now += 24 * 60 * 60_000
        other.foreground()
        XCTAssertEqual(1, phone.paths.filter { $0 == "/a/\(key)" }.count)
        phone.gone = nil
        phone.now += 24 * 60 * 60_000
        other.foreground()
        XCTAssertEqual(0, other.waitingRecords)
    }

    /// The app as it opens with another key.
    private func otherKey(_ phone: Phone, _ appKey: String) -> Engine {
        let e = engine(phone, appKey)
        e.start()
        return e
    }

    func testAChoiceIsKeptForAsLongAsOurAnswerSays() {
        let day: Int64 = 24 * 60 * 60_000
        let phone = Phone()
        var answered = JSON.parse(answer("answer-eu"))!.object!
        answered["days"] = .number(184)
        phone.answerText = JSON.object(answered).text
        let e = started(phone)
        let s = Screen()
        e.openChoices(s)
        e.choose(s.windows[0].drawn, "accept_all")
        let chosen = phone.now

        // With no connection, the time kept with the answer still holds.
        phone.online = false
        phone.now = chosen + 183 * day
        XCTAssertEqual([.analytics, .marketing], allowed(started(phone)))
        phone.now = chosen + 185 * day
        XCTAssertEqual([], allowed(started(phone)))
    }

    func testANewAppKeyKeepsEarlierRefusalsAndNeverAYes() {
        let phone = Phone()
        phone.answerText = answer("answer-us")
        let e = started(phone)
        let s = Screen()
        e.openChoices(s)
        e.choose(s.windows[0].drawn, "reject_all")
        XCTAssertEqual([], allowed(e))

        XCTAssertEqual([], allowed(otherKey(phone, "zzzz0000zzzz0000")))
        // Still so on the next launch, and under a third key.
        XCTAssertEqual([], allowed(otherKey(phone, "zzzz0000zzzz0000")))
        XCTAssertEqual([], allowed(otherKey(phone, "yyyy0000yyyy0000")))

        // A new choice speaks for itself.
        let second = Screen()
        let other = otherKey(phone, "zzzz0000zzzz0000")
        other.openChoices(second)
        other.choose(second.windows[0].drawn, "accept_all")
        XCTAssertEqual(Set(Purpose.allCases), allowed(otherKey(phone, "zzzz0000zzzz0000")))
    }

    func testACarriedRefusalLastsAsLongAsTheChoiceWouldButANoToAdvertisingStays() {
        let phone = Phone()
        phone.answerText = answer("answer-us")
        let e = started(phone)
        let s = Screen()
        e.openChoices(s)
        e.choose(s.windows[0].drawn, "reject_all")
        phone.now += 400 * 24 * 60 * 60_000
        let other = otherKey(phone, "zzzz0000zzzz0000")
        XCTAssertFalse(other.isAllowed(.marketing))
        XCTAssertTrue(other.isAllowed(.analytics))
    }

    func testANewAppKeyDoesNotCarryAYesWhereAYesIsNeeded() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        press(e, s, "accept_all")
        XCTAssertEqual([], allowed(otherKey(phone, "zzzz0000zzzz0000")))
    }

    /// Canada's rule: it asks before advertising and only tells about the rest.
    private func underCanadasRule(_ text: String) -> String {
        changed(text, "rule", JSON.parse("""
            {"id":"ca-notice","model":"opt-in","perPurpose":{"functional":"notice",\
            "analytics":"notice","marketing":"ask"},"gpc":false,"usLinks":false,"texts":"ca"}
            """)!)
    }

    func testOKOnANoticeUnderANewKeyKeepsWhatWasRefused() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        e.showIfNeeded(s)
        press(e, s, "reject_all")

        phone.answerText = answer("answer-us")
        let other = otherKey(phone, "zzzz0000zzzz0000")
        let notice = Screen()
        other.showIfNeeded(notice)
        XCTAssertEqual(1, notice.banners.count)
        press(other, notice, "notice_ok")
        XCTAssertEqual([], allowed(other))
        XCTAssertFalse(other.mayAskTracking)

        // The rule moves to one that only tells about measuring: the no still holds.
        phone.answerText = underCanadasRule(answer("answer-us"))
        phone.now += 25 * 60 * 60_000
        other.foreground()
        XCTAssertEqual([], allowed(other))
        XCTAssertEqual([], allowed(otherKey(phone, "yyyy0000yyyy0000")))
    }

    func testOKOnANoticeUnderOneNewKeyDoesNotLoseTheNoForTheNext() {
        let phone = Phone()
        phone.answerText = underCanadasRule(
            changed(answer("answer-us"), "config.purposes", JSON.parse("[\"analytics\"]")!))
        let e = started(phone)
        let s = Screen()
        e.openChoices(s)
        e.choose(s.windows[0].drawn, "reject_all")
        let other = otherKey(phone, "zzzz0000zzzz0000")
        let notice = Screen()
        other.showIfNeeded(notice)
        press(other, notice, "notice_ok")
        XCTAssertEqual([], allowed(other))
        XCTAssertEqual([], allowed(otherKey(phone, "yyyy0000yyyy0000")))
    }

    func testASavedSwitchIsCarriedByItself() {
        let phone = Phone()
        phone.answerText = answer("answer-us")
        let e = started(phone)
        let s = Screen()
        e.openChoices(s)
        var saved = e.granted
        saved[.marketing] = false
        e.choose(s.windows[0].drawn, "custom", custom: saved)
        let other = otherKey(phone, "zzzz0000zzzz0000")
        XCTAssertFalse(other.isAllowed(.marketing))
        XCTAssertTrue(other.isAllowed(.analytics))
        // The choices window shows it off.
        XCTAssertFalse(other.granted[.marketing])
        XCTAssertTrue(other.granted[.analytics])
        XCTAssertFalse(other.mayAskTracking)
    }

    func testTheConsentIdStaysAndIsShownOnlyOnceThereIsOne() {
        let phone = Phone()
        let e = started(phone)
        let s = Screen()
        e.openChoices(s)
        XCTAssertNil(s.windows[0].consentId)
        e.choose(s.windows[0].drawn, "accept_all")
        e.openChoices(s)
        let line = s.windows[1].consentId
        e.choose(s.windows[1].drawn, "reject_all")
        e.openChoices(s)
        XCTAssertEqual(line, s.windows[2].consentId)
        XCTAssertEqual(body(phone.posts[0])["consentId"], body(phone.posts[1])["consentId"])
        XCTAssertNotEqual(body(phone.posts[0])["eventId"], body(phone.posts[1])["eventId"])
    }

    func testUnreadableStateAllowsNothing() {
        let phone = Phone()
        phone.state = "{not json"
        phone.online = false
        XCTAssertEqual([], allowed(started(phone)))
    }

    func testAppKeyShape() {
        XCTAssertTrue(Engine.isAppKey(key))
        XCTAssertFalse(Engine.isAppKey("APP0KEY1APP0KEY1"))
        XCTAssertFalse(Engine.isAppKey("short"))
    }

    func testABooleanIsNotANumber() {
        XCTAssertEqual(.number(1), JSON.parse("1"))
        XCTAssertEqual(.bool(true), JSON.parse("true"))
        XCTAssertNil(Choices(json: JSON.parse("{\"functional\":1,\"analytics\":0,\"marketing\":0}")))
    }
}
