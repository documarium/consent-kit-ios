import Foundation

/// The phone, as the engine needs it. Every call and every answer is on one thread.
public protocol EngineHost: AnyObject {
    /// Milliseconds since 1970.
    var now: Int64 { get }
    /// The one stored text, or `nil`.
    func load() -> String?
    /// Written in one piece.
    func save(_ state: String)
    /// The starting file the developer added, or `nil`.
    var startingFile: String? { get }
    /// A status of 0 is no answer at all.
    func get(_ path: String, _ response: @escaping (Int, String?) -> Void)
    func post(_ path: String, _ json: String, _ response: @escaping (Int) -> Void)
    func after(_ millis: Int64, _ run: @escaping () -> Void)
    func newId() -> String
    /// The phone's languages, the most wanted first.
    var languages: [String] { get }
    /// The app is a developer's trial copy.
    var trialCopy: Bool { get }
    var appVersion: String? { get }
    func log(_ message: String)
}

/// Where screens are put.
public protocol Presenter: AnyObject {
    /// Whether one of our screens is already up.
    var isShowing: Bool { get }
    /// `false` when it could not be shown now; the engine keeps the wish.
    func show(_ banner: Banner) -> Bool
    func show(_ window: ChoicesWindow)
}

/// One listener of `Engine.onChange`, which `stop` ends: it is not called after that, not even in
/// the round of calls that is under way.
public final class Listening {
    fileprivate var call: ((Set<Purpose>) -> Void)?

    public init(_ call: @escaping (Set<Purpose>) -> Void) { self.call = call }

    public func stop() { call = nil }
}

/// Everything the kit does that is not drawing: what is stored, when we are asked, what is allowed,
/// and what is sent. Every call but `isAllowed` is made on one thread.
public final class Engine {
    /// How long the first screen waits for our answer when there is none yet.
    static let firstWaitMs: Int64 = 2_000
    static let hourMs: Int64 = 3_600_000
    static let dayMs: Int64 = 24 * hourMs
    /// After a failed ask: three more tries that day, further apart each time.
    static let askRetryMs: [Int64] = [60_000, 600_000, hourMs]
    /// A record that did not arrive: after 1 minute, 10 minutes, 1 hour, then at each launch.
    static let sendRetryMs: [Int64] = [60_000, 600_000, hourMs]
    static let queueMax = 50
    /// A record our address calls malformed is given up after this many, counted once a day.
    static let refusalsMax = 5

    private struct Queued {
        let id: String
        let key: String
        let body: JSON
        var refusals: Int
        /// When the last one was counted.
        var refusedAt: Int64 = 0
        /// When our address last didn't know the key, one the app no longer has.
        var notFoundAt: Int64 = 0

        var json: JSON {
            .object(["key": .string(key), "body": body, "refusals": .number(Double(refusals)),
                     "refusedAt": .number(Double(refusedAt)),
                     "notFoundAt": .number(Double(notFoundAt))])
        }
    }

    private let host: EngineHost
    private let parity: Parity
    private let bundledWords: [String: WordSet]
    private let bundledOrder: [String]
    private let appKey: String
    private let kitVersion: String
    private let parityHash: String
    private let platform: String
    private var listeners: [Listening] = []

    // The stored state.
    private var choice: Stored?
    /// The choice made under an app key used before, kept only for what it refused.
    private var earlier: Stored?
    private var answer: String?
    private var answerAt: Int64 = 0
    private var highestConfigVersion = 0
    private var answerWords: [String: WordSet] = [:]
    private var triesFrom: Int64 = 0
    private var failedAsks = 0
    private var queue: [Queued] = []

    private let lock = NSLock()
    private var allowedNow: Set<Purpose> = []
    private var asking = false
    /// After a failed ask, nothing asks again before this.
    private var askAfter: Int64 = 0
    /// The record being sent, by its event ID, if one is.
    private var inFlight: String?
    private var sendRetries = 0
    /// Only the newest timer for sending does anything.
    private var sendTimer = 0
    private weak var waiting: Presenter?
    /// The first screen is waiting for our answer; nothing else may show it sooner.
    private var holding = false

    /// `nil` when the app words cannot be read.
    public init?(host: EngineHost, parity: Parity, appWords: String, appKey: String,
                 kitVersion: String, parityHash: String, platform: String) {
        guard let languages = JSON.parse(appWords)?["languages"]?.object else { return nil }
        var words: [String: WordSet] = [:]
        for (lang, w) in languages {
            guard let hash = w["hash"]?.string, let strings = w["strings"]?.object else {
                return nil
            }
            words[lang] = WordSet(hash: hash, strings: WordSet.strings(strings))
        }
        guard words["en"] != nil else { return nil }
        self.host = host
        self.parity = parity
        self.bundledWords = words
        self.bundledOrder = ["en"] + words.keys.filter { $0 != "en" }.sorted()
        self.appKey = appKey
        self.kitVersion = kitVersion
        self.parityHash = parityHash
        self.platform = platform
    }

    public static func isAppKey(_ key: String) -> Bool {
        key.utf8.count == 16
            && key.utf8.allSatisfy { ($0 >= 48 && $0 <= 57) || ($0 >= 97 && $0 <= 122) }
    }

    // MARK: - The five calls

    public func start() {
        load()
        if current() == nil && host.startingFile == nil && host.trialCopy {
            host.log("No starting file: on a first launch without a connection nothing is shown "
                + "and nothing is allowed. A consent-start.json file in your app covers that.")
        }
        refresh(always: false)
        flush()
        maybeAsk()
    }

    public func showIfNeeded(_ presenter: Presenter) {
        waiting = presenter
        if answer == nil && asking {
            holding = true
            host.after(Engine.firstWaitMs) {
                self.holding = false
                self.resolveShow()
            }
        } else {
            resolveShow()
        }
    }

    /// The switches' state for the choices window.
    public var granted: Choices {
        guard let s = current(), active(s), let d = drawn(s) else { return .none }
        return decide(d).granted
    }

    /// Whether Apple's tracking question may be asked: the person has pressed a button, that
    /// choice still holds, and it left marketing allowed. Allowed by a notice alone is not enough.
    public var mayAskTracking: Bool {
        guard let s = current(), active(s), let d = drawn(s) else { return false }
        let decision = decide(d)
        return decision.valid != nil && decision.granted[.marketing]
    }

    /// Safe to call from any thread.
    public func isAllowed(_ purpose: Purpose) -> Bool {
        allowed.contains(purpose)
    }

    private var allowed: Set<Purpose> {
        lock.lock()
        defer { lock.unlock() }
        return allowedNow
    }

    /// Called at once with what is allowed now, and again after every change.
    public func onChange(_ listening: Listening) {
        listeners.append(listening)
        listening.call?(allowed)
    }

    @discardableResult
    public func onChange(_ listener: @escaping (Set<Purpose>) -> Void) -> Listening {
        let listening = Listening(listener)
        onChange(listening)
        return listening
    }

    /// The app came to the front: ask again when a day has passed, and send what waits.
    public func foreground() {
        sendRetries = 0
        refresh(always: false)
        flush()
        maybeAsk()
        resolveShow()
    }

    public func openChoices(_ presenter: Presenter, marketingFirst: Bool = false) {
        guard let s = current(), active(s), let d = drawn(s),
              let window = Builder.window(parity, d, words(d, s), decide(d).granted,
                                          consentId: choice?.id, marketingFirst: marketingFirst)
        else {
            host.log("The choices cannot be opened: there are no settings yet, or it is off.")
            return
        }
        presenter.show(window)
    }

    /// A press on a screen. `action` is `accept_all`, `reject_all`, `custom` or `notice_ok`;
    /// `custom` is the switches; `press` is `no-sale` for Do Not Sell or Share.
    public func choose(_ drawn: Drawn, _ action: String, custom: Choices? = nil,
                       press: String? = nil) {
        waiting = nil
        let d = decide(drawn)
        let o = Choosing.afterChoice(action, custom: custom, press: press, rule: drawn.rule,
                                     declared: drawn.config.purposes, granted: d.granted,
                                     noAds: d.noAds, noSold: d.noSold, sold: d.sold,
                                     previous: d.valid?.c)
        let id = choice?.id ?? host.newId()
        let now = host.now
        // OK on a notice chooses nothing: what was refused before it still speaks.
        if action != "notice_ok" { earlier = nil }
        choice = Stored(id: id, c: o.choices, a: o.action, optInModel: drawn.rule.optIn, at: now,
                        cv: drawn.config.configVersion, pv: drawn.config.purposesVersion,
                        rv: drawn.config.reaskAcceptedVersion, n: o.noAds, s: o.noSold)
        if Engine.isRecorded(o) { enqueue(record(drawn, o, id, now)) }
        save()
        refresh(always: true)
        sendRetries = 0
        flush()
    }

    // MARK: - What is allowed

    private func current() -> Settings? {
        if var s = Settings(answer, needsRule: true) {
            // Words arrive beside the settings and are kept apart from them.
            s.words = answerWords
            return s
        }
        var file = Settings(host.startingFile, needsRule: false)
        file?.rule = nil
        return file
    }

    private func active(_ s: Settings) -> Bool {
        if s.status == "off" { return false }
        // A banner being tried shows in a trial copy only.
        return s.status != "test" || host.trialCopy
    }

    private func wordsFor(_ lang: String, _ newer: [String: WordSet]) -> WordSet {
        newer[lang] ?? bundledWords[lang] ?? bundledWords["en"]!
    }

    private func drawn(_ s: Settings) -> Drawn? {
        guard let config = s.config else { return nil }
        let rule: Rule
        let from: String
        if s.status == "test" {
            rule = s.testRule ?? parity.strictRule
            from = s.rule == nil ? "default" : "answer"
        } else if let r = s.rule {
            rule = r
            from = "answer"
        } else {
            rule = parity.strictRule
            from = "default"
        }
        let mine = config.languages.filter { bundledWords[$0] != nil }
        var lang = Words.pickLanguage(mine, host.languages, ruleId: rule.id)
        if bundledWords[lang] == nil { lang = "en" }
        return Drawn(rule: rule, ruleFrom: from, config: config, lang: lang,
                     wordsHash: wordsFor(lang, s.words).hash,
                     elsewhere: s.elsewhere, optInDays: s.optInDays)
    }

    private func words(_ d: Drawn, _ s: Settings) -> Words {
        // A newer set is laid over ours, so a key it lacks is never blank.
        let bundled = bundledWords[d.lang] ?? bundledWords["en"]!
        let all = bundled.strings.merging(wordsFor(d.lang, s.words).strings) { _, newer in newer }
        return Words(strings: all, lang: d.lang, hash: d.wordsHash, usLinks: d.rule.usLinks)
    }

    private func decide(_ d: Drawn) -> Decide.Decision {
        let c = d.config
        var decision = Decide.decide(rule: d.rule, declared: c.purposes,
                                     purposesVersion: c.purposesVersion,
                                     reaskAcceptedVersion: c.reaskAcceptedVersion,
                                     measuringSold: c.measuringSold, stored: choice, now: host.now,
                                     gpc: false, optInDays: d.optInDays)
        if let earlier = earlier {
            Decide.carry(&decision, d.rule, earlier, host.now, d.optInDays)
        }
        return decision
    }

    /// Works out what is allowed and tells the listeners when it changed, or when told to.
    private func refresh(always: Bool) {
        var next: Set<Purpose> = []
        if let s = current(), active(s), let d = drawn(s) {
            let granted = decide(d).granted
            next = Set(Purpose.allCases.filter { granted[$0] })
        }
        lock.lock()
        let changed = next != allowedNow
        allowedNow = next
        lock.unlock()
        if changed || always {
            listeners.removeAll { $0.call == nil }
            for l in listeners { l.call?(next) }
        }
    }

    // MARK: - Showing

    private func resolveShow() {
        guard !holding, let presenter = waiting else { return }
        // Shown when an answer comes.
        guard let s = current() else { return }
        if !active(s) {
            // A starting file that says off or test is not the last word: the answer may differ.
            if answer != nil { waiting = nil }
            return
        }
        if presenter.isShowing { return }
        guard let d = drawn(s) else { return }
        let decision = decide(d)
        if decision.ask == .none {
            waiting = nil
            return
        }
        guard let banner = Builder.banner(parity, d, words(d, s), decision, middle: s.middle) else {
            host.log("This screen needs a newer kit: nothing is shown and nothing is allowed.")
            waiting = nil
            return
        }
        if presenter.show(banner) { waiting = nil }
    }

    // MARK: - Asking our address

    private func due(_ now: Int64) -> Bool {
        if answer == nil { return true }
        let every = Int64(Settings(answer, needsRule: true)?.everyHours ?? 24) * Engine.hourMs
        return now - answerAt >= every || answerAt - now > Engine.dayMs
    }

    private func maybeAsk() {
        let now = host.now
        if asking || !due(now) || (now < askAfter && askAfter - now <= Engine.dayMs) { return }
        if now - triesFrom >= Engine.dayMs || triesFrom - now > Engine.dayMs {
            triesFrom = now
            failedAsks = 0
        }
        if failedAsks > Engine.askRetryMs.count { return }
        asking = true
        let s = current()
        var mine = (s?.config?.languages ?? []).filter { bundledWords[$0] != nil }
        if mine.isEmpty { mine = bundledOrder }
        var lang = Words.pickLanguage(mine, host.languages,
                                      ruleId: s?.rule?.id ?? parity.strictRule.id)
        if bundledWords[lang] == nil { lang = "en" }
        let hash = wordsFor(lang, answerWords).hash
        host.get("/k/\(appKey).json?w=\(hash)&l=\(lang)") { status, body in
            self.answered(status, body)
        }
    }

    private func answered(_ status: Int, _ body: String?) {
        asking = false
        let s = status == 200 ? Settings(body, needsRule: true) : nil
        let older = (s?.config?.configVersion).map { $0 < highestConfigVersion } ?? false
        if let s = s, let body = body, !older {
            failedAsks = 0
            askAfter = 0
            answerAt = host.now
            if let config = s.config { highestConfigVersion = config.configVersion }
            var only = JSON.parse(body)?.object ?? [:]
            only["words"] = nil
            only["wordsByLanguage"] = nil
            answer = JSON.object(only).text
            answerWords.merge(s.words) { _, newer in newer }
        } else {
            failedAsks += 1
            if failedAsks <= Engine.askRetryMs.count {
                askAfter = host.now + Engine.askRetryMs[failedAsks - 1]
                host.after(Engine.askRetryMs[failedAsks - 1]) {
                    // The timer's clock is not the wall clock: it may be early by the latter.
                    self.askAfter = 0
                    self.maybeAsk()
                }
            }
        }
        save()
        refresh(always: false)
        holding = false
        resolveShow()
    }

    // MARK: - Records

    /// A notice's OK is not a record, and neither is a choice that says nothing.
    private static func isRecorded(_ o: Choosing.Outcome) -> Bool {
        if o.action == "notice_ok" { return false }
        if o.action == "accept_all" { return o.choices.any }
        return o.action != "reject_all" || !o.choices.any
    }

    private static func isVersion(_ v: String) -> Bool {
        let s = v.unicodeScalars
        return !s.isEmpty && s.count <= 64
            && s.allSatisfy { $0.value >= 33 && $0.value <= 126 && $0 != "<" && $0 != ">" }
    }

    private static func instant(_ millis: Int64) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date(timeIntervalSince1970: Double(millis) / 1000))
    }

    private func record(_ d: Drawn, _ o: Choosing.Outcome, _ consentId: String,
                        _ now: Int64) -> Queued {
        let eventId = host.newId()
        var r: [String: JSON] = [
            "v": .number(2),
            "eventId": .string(eventId),
            "consentId": .string(consentId),
            "action": .string(o.action),
            "choices": o.choices.json,
            "chosenAt": .string(Engine.instant(now)),
            "platform": .string(platform),
            "sentBy": .string("kit"),
            "language": .string(d.lang),
            "shownRule": .string(d.rule.id),
            "ruleFrom": .string(d.ruleFrom),
            "ruleTableVersion": .string(d.config.ruleTableVersion),
            "configVersion": .number(Double(d.config.configVersion)),
            "policyCopy": d.config.policyCopy.map { .number(Double($0)) } ?? .null,
            "parityHash": .string(parityHash),
            "wordsHash": .string(d.wordsHash),
            "kitVersion": .string(kitVersion),
            "build": .string(host.trialCopy ? "debug" : "release"),
        ]
        if let v = host.appVersion, Engine.isVersion(v) { r["appVersion"] = .string(v) }
        return Queued(id: eventId, key: appKey, body: .object(r), refusals: 0)
    }

    /// A yes to everything, which a later record may stand in for; a no is never dropped.
    private static func droppable(_ item: Queued) -> Bool {
        let action = item.body["action"]?.string ?? ""
        if action == "reject_all" || action == "withdraw" { return false }
        if action == "accept_all" { return true }
        let c = item.body["choices"]
        return Purpose.allCases.allSatisfy { c?[$0.key]?.bool == true }
    }

    private func enqueue(_ item: Queued) {
        queue.append(item)
        // The newest is never dropped, nor is the one being sent.
        var i = 0
        while queue.count > Engine.queueMax && i < queue.count - 1 {
            if queue[i].id != inFlight && Engine.droppable(queue[i]) { queue.remove(at: i) } else { i += 1 }
        }
    }

    public func flush() {
        guard inFlight == nil, let item = next() else { return }
        inFlight = item.id
        host.post("/a/\(item.key)", item.body.text) { status in self.sent(item.id, status) }
    }

    /// The oldest record that may go now. One whose key the app no longer has, and that our address
    /// did not know, waits a day so that it holds nothing back. It is kept: that key may work again.
    private func next() -> Queued? {
        let now = host.now
        return queue.first { $0.key == appKey || abs(now - $0.notFoundAt) >= Engine.dayMs }
    }

    private func sent(_ id: String, _ status: Int) {
        inFlight = nil
        if status == 404, let at = queue.firstIndex(where: { $0.id == id }), queue[at].key != appKey {
            queue[at].notFoundAt = host.now
            save()
            flush()
            return
        }
        let arrived = status >= 200 && status < 300
        let malformed = status == 400 || status == 413 || status == 415
        if let at = queue.firstIndex(where: { $0.id == id }) {
            if malformed && abs(host.now - queue[at].refusedAt) >= Engine.dayMs {
                queue[at].refusals += 1
                queue[at].refusedAt = host.now
            }
            // A refused yes with a later record behind it goes now: that one stands in for it, and
            // would otherwise wait for days. A refused no is never passed.
            let stoodInFor = malformed && at < queue.count - 1 && Engine.droppable(queue[at])
            if arrived || stoodInFor || (malformed && queue[at].refusals >= Engine.refusalsMax) {
                queue.remove(at: at)
                save()
                if arrived { sendRetries = 0 }
                flush()
                return
            }
        }
        save()
        if sendRetries < Engine.sendRetryMs.count {
            let wait = Engine.sendRetryMs[sendRetries]
            sendRetries += 1
            sendTimer += 1
            let mine = sendTimer
            host.after(wait) { if mine == self.sendTimer { self.flush() } }
        }
    }

    /// How many records wait to be sent.
    public var waitingRecords: Int { queue.count }

    // MARK: - Storage

    private func load() {
        guard let text = host.load() else { return }
        guard let o = JSON.parse(text), o.object != nil else {
            host.log("The stored state could not be read; nothing is allowed until asked again.")
            return
        }
        for item in o["queue"]?.array ?? [] {
            guard let key = item["key"]?.string, let body = item["body"], body.object != nil,
                  let id = body["eventId"]?.string
            else { continue }
            queue.append(Queued(id: id, key: key, body: body,
                                refusals: item["refusals"]?.int ?? 0,
                                refusedAt: Int64(item["refusedAt"]?.number ?? 0),
                                notFoundAt: Int64(item["notFoundAt"]?.number ?? 0)))
        }
        // Another app key is another banner: its settings and choices are not this one's,
        // but a no given before is still a no.
        guard o["appKey"]?.string == appKey else {
            let last = Stored(json: o["choice"])
            let before = Stored(json: o["earlier"])
            earlier = before != nil && last?.a == "notice_ok" ? before : last ?? before
            return
        }
        choice = Stored(json: o["choice"])
        earlier = Stored(json: o["earlier"])
        answer = o["answer"]?.string
        answerAt = Int64(o["answerAt"]?.number ?? 0)
        highestConfigVersion = o["highestConfigVersion"]?.int ?? 0
        triesFrom = Int64(o["triesFrom"]?.number ?? 0)
        failedAsks = o["failedAsks"]?.int ?? 0
        // Words from an older kit may be older than the ones this kit carries.
        if o["kit"]?.string == kitVersion {
            for (lang, w) in o["words"]?.object ?? [:] {
                if let hash = w["hash"]?.string, let strings = w["strings"]?.object {
                    answerWords[lang] = WordSet(hash: hash, strings: WordSet.strings(strings))
                }
            }
        }
    }

    private func save() {
        var o: [String: JSON] = [
            "appKey": .string(appKey),
            "kit": .string(kitVersion),
            "answerAt": .number(Double(answerAt)),
            "highestConfigVersion": .number(Double(highestConfigVersion)),
            "triesFrom": .number(Double(triesFrom)),
            "failedAsks": .number(Double(failedAsks)),
            "words": .object(answerWords.mapValues { $0.json }),
            "queue": .array(queue.map { $0.json }),
        ]
        if let c = choice { o["choice"] = c.json }
        if let e = earlier { o["earlier"] = e.json }
        if let a = answer { o["answer"] = .string(a) }
        host.save(JSON.object(o).text)
    }
}
