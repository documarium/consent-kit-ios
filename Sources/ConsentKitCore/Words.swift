import Foundation

/// One language's app words and how they are put together: the website's word functions, ported and
/// held to the `appWords` cases.
public struct Words: Sendable {
    private static let rightToLeftLanguages: Set<String> = ["ar", "he", "fa", "ur"]

    private let strings: [String: String]
    public let lang: String
    public let hash: String
    private let american: Bool

    public init(strings: [String: String], lang: String, hash: String, usLinks: Bool) {
        self.strings = strings
        self.lang = lang
        self.hash = hash
        self.american = usLinks && lang == "en"
    }

    public var rightToLeft: Bool {
        Words.rightToLeftLanguages.contains(Words.primary(lang.lowercased()))
    }

    private static func primary(_ code: String) -> String {
        code.split(separator: "-", omittingEmptySubsequences: false).first.map(String.init) ?? ""
    }

    private func raw(_ key: String) -> String { strings[key] ?? "" }

    private static func usSpelling(_ text: String) -> String {
        var out = text.replacingOccurrences(of: "(?i)(analy|personali)s", with: "$1z",
                                            options: .regularExpression)
        if let first = out.range(of: "honoured") { out.replaceSubrange(first, with: "honored") }
        return out
    }

    /// Fills `{name}` from the pairs given; a name not given stays as written.
    private static func fill(_ text: String, _ vars: [String: String]) -> String {
        var out = ""
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "{") {
            out += rest[..<open]
            let after = rest.index(after: open)
            var end = after
            while end < rest.endIndex, rest[end].isASCII,
                  rest[end].isLetter || rest[end].isNumber || rest[end] == "_" {
                end = rest.index(after: end)
            }
            if end > after, end < rest.endIndex, rest[end] == "}" {
                let name = String(rest[after..<end])
                out += vars[name] ?? "{\(name)}"
                rest = rest[rest.index(after: end)...]
            } else {
                out += "{"
                rest = rest[after...]
            }
        }
        return out + rest
    }

    /// One string by its key, filled in.
    public func t(_ key: String, _ vars: [String: String] = [:]) -> String {
        let text = raw(key)
        return Words.fill(american ? Words.usSpelling(text) : text, vars)
    }

    static func joinList(_ items: [String], _ separator: String, _ and: String) -> String {
        guard let last = items.last else { return "" }
        if items.count == 1 { return last }
        return items.dropLast().joined(separator: separator) + and + last
    }

    /// The purposes in words, with Google named last when one of its scripts gets data.
    public func purposeList(_ purposes: [Purpose], _ scripts: [Config.Script]) -> String {
        var items = purposes.map { t("purpose.\($0.key)") }
        let google = scripts.contains { s in
            guard s.google, let p = Purpose(rawValue: s.purpose) else { return false }
            return (p == .analytics || p == .marketing) && purposes.contains(p)
        }
        if google { items.append(t("google")) }
        return Words.joinList(items, raw("list.separator"), raw("list.and"))
    }

    public static func runningUnasked(_ purposes: [Purpose], _ rule: Rule) -> [Purpose] {
        purposes.filter { !rule.asks($0) }
    }

    /// What the settings link and the window are called.
    public func settings(usLinks: Bool, ownReopenLink: Bool) -> String {
        t(usLinks && !ownReopenLink ? "privacyChoices" : "reopen")
    }

    /// The language's own full stop, taken from the end of `notice.text`.
    public var fullStop: String {
        raw("notice.text").last.map(String.init) ?? ""
    }

    /// Whether the window says these tools can identify a person or build a profile.
    static func saysProfiles(_ ruleId: String, _ purposes: [Purpose]) -> Bool {
        ruleId == "ca-qc-opt-in"
            && (purposes.contains(.analytics) || purposes.contains(.marketing))
    }

    /// Whether a choice's six months are said in the window.
    static func saysKept(_ ruleId: String) -> Bool { ruleId == "ca-qc-opt-in" }

    /// Whether the data a purpose's tools use is said under its switch.
    static func saysUses(_ ruleId: String, _ purpose: Purpose) -> Bool {
        ruleId == "eu-opt-in" && (purpose == .analytics || purpose == .marketing)
    }

    public static func saysSale(_ texts: String, _ purposes: [Purpose],
                                _ measuringSold: Bool) -> Bool {
        texts == "us" && (purposes.contains(.marketing) || measuringSold)
    }

    /// A text split where `{name}` goes, so a link can stand there.
    public func splitAt(_ key: String, _ name: String,
                        _ vars: [String: String] = [:]) -> (String, String) {
        var all = vars
        all[name] = "\u{0}"
        let parts = t(key, all).split(separator: "\u{0}", omittingEmptySubsequences: false)
        return (parts.first.map(String.init) ?? "",
                parts.count > 1 ? String(parts[1]) : "")
    }

    /// How many companies would receive personal data, and that it may leave the European
    /// Economic Area where one of them may process it there. `nil` where no company is listed.
    public func receivesWords(_ recipients: Config.Recipients?) -> String? {
        guard let r = recipients, !r.names.isEmpty else { return nil }
        // Up to ten the number is a word, each count with a sentence of its own.
        var text = r.count <= 10 ? t("text.receives.\(r.count)") : ""
        if text.isEmpty { text = t("text.receives", ["count": String(r.count)]) }
        return r.abroad == nil ? text : text + " " + t("text.receives.abroad")
    }

    /// The first screen's words before its settings link and after it.
    /// `receives` is `receivesWords`, where it is said.
    public func firstWords(_ name: String, running: String?, asking: String,
                           receives: String? = nil) -> (String, String) {
        let question = t(running == nil ? "text" : "text.more", ["purposes": asking])
        var before = ""
        if let running = running {
            before = t("notice.text", ["name": name, "purposes": running]) + " "
        }
        let withdraw = splitAt("text.withdraw", "button")
        let said = receives.map { $0 + " " } ?? ""
        return (before + question + " " + said + withdraw.0, withdraw.1)
    }

    /// The notice's sentence, and that information may be sold where it may.
    public func noticeWords(_ name: String, _ purposes: String, sale: Bool) -> String {
        let text = t("notice.text", ["name": name, "purposes": purposes])
        return sale ? text + " " + t("notice.sale") : text
    }

    /// Which language to speak, from the app's languages and the phone's.
    public static func pickLanguage(_ languages: [String], _ visitor: [String],
                                    ruleId: String) -> String {
        func find(_ code: String?) -> String? {
            guard let code = code else { return nil }
            return languages.first { $0.lowercased() == code }
        }
        for rawCode in visitor {
            let want = rawCode.lowercased()
            let first = primary(want)
            var mapped: String?
            if first == "zh" {
                let traditional = want.range(of: "-(tw|hk|mo|hant)\\b",
                                             options: .regularExpression) != nil
                mapped = traditional ? "zh-hant" : "zh-hans"
            } else if first == "no" || first == "nn" {
                mapped = "nb"
            } else if first == "tl" {
                mapped = "fil"
            }
            if let hit = find(want) ?? find(mapped)
                ?? languages.first(where: { primary($0.lowercased()) == first }) {
                return hit
            }
        }
        if ruleId == "br-opt-in" { return "pt-BR" }
        if ruleId == "ca-qc-opt-in" { return "fr" }
        return languages.first ?? "en"
    }
}
