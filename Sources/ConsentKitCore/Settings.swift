/// One language's words as the service sends them or the kit carries them.
public struct WordSet: Sendable {
    public let hash: String
    public let strings: [String: String]

    public init(hash: String, strings: [String: String]) {
        self.hash = hash
        self.strings = strings
    }

    var json: JSON {
        .object(["hash": .string(hash), "strings": .object(strings.mapValues { JSON.string($0) })])
    }

    static func isHash(_ s: String) -> Bool {
        s.utf8.count == 64 && s.utf8.allSatisfy { ($0 >= 48 && $0 <= 57) || ($0 >= 97 && $0 <= 102) }
    }

    /// The strings of an object whose values are strings; others are left out.
    static func strings(_ o: [String: JSON]) -> [String: String] {
        o.compactMapValues { $0.string }
    }
}

/// The settings in force: from our last good answer, or from the starting file.
public struct Settings: Sendable {
    /// `on`, `test` or `off`.
    public let status: String
    public let everyHours: Int
    public let config: Config?
    /// The rule the answer gave for where the phone was; `nil` in a starting file.
    public var rule: Rule?
    public let testRule: Rule?
    public let middle: Bool
    public private(set) var elsewhere = false
    /// How long a choice made under an opt-in rule is kept here, where the answer says.
    public private(set) var optInDays = Decide.consentOptInDays
    /// Words the text carried, by language.
    public var words: [String: WordSet]

    /// Reads an answer or a starting file. `nil` when it is not one the kit can use.
    /// An answer must carry the rule; a starting file has none.
    public init?(_ text: String?, needsRule: Bool) {
        guard let o = JSON.parse(text), let status = o["status"]?.string,
              status == "on" || status == "test" || status == "off"
        else { return nil }
        self.status = status
        if let every = o["every"]?.number, every >= 1, every <= 8760 {
            everyHours = Int(every)
        } else {
            everyHours = 24
        }
        if status == "off" {
            config = nil
            rule = nil
            testRule = nil
            middle = false
            words = [:]
            return
        }
        guard let config = Config(json: o["config"]) else { return nil }
        self.config = config
        if let r = o["rule"] {
            guard let rule = Rule(json: r) else { return nil }
            self.rule = rule
        } else if needsRule {
            return nil
        } else {
            rule = nil
        }
        testRule = Rule(json: o["testRule"])
        middle = o["middle"]?.bool ?? false
        elsewhere = o["elsewhere"]?.bool ?? false
        if let days = o["days"]?.number, days >= 1, days <= 36500 { optInDays = Int(days) }
        var words: [String: WordSet] = [:]
        Settings.add(&words, o["words"])
        for (_, w) in o["wordsByLanguage"]?.object ?? [:] { Settings.add(&words, w) }
        self.words = words
    }

    private static func add(_ into: inout [String: WordSet], _ w: JSON?) {
        guard let lang = w?["lang"]?.string, let hash = w?["hash"]?.string,
              let strings = w?["strings"]?.object, WordSet.isHash(hash)
        else { return }
        into[lang] = WordSet(hash: hash, strings: WordSet.strings(strings))
    }
}
