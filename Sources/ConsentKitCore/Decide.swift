/// Whether to ask, as one function: the website banner's `decideAsk`, ported. Held to
/// `parity/cases.json` with the website and the Android kit; change none of them alone.
public enum Decide {
    static let dayMs: Int64 = 86_400_000
    public static let consentOptInDays = 182
    public static let consentNoticeDays = 365
    /// The actions a person took on the banner: only these grant under an opt-in rule.
    static let explicit: Set<String> = ["accept_all", "custom", "reject_all", "withdraw"]

    public struct Decision: Sendable {
        public enum Ask: String, Sendable { case first, notice, none }

        /// The declared purposes the rule asks about.
        public let asking: [Purpose]
        /// The stored choice, if still in force.
        public let valid: Stored?
        public let noAds: Bool
        public let noSold: Bool
        /// Under the US rule, measuring by a company that may use the data itself is a sale.
        public let sold: Bool
        public let granted: Choices
        public let ask: Ask
    }

    static func withinConsentAge(_ s: Stored, _ now: Int64) -> Bool {
        let age = now - s.at
        let days = Int64(s.optInModel ? consentOptInDays : consentNoticeDays)
        return age >= -dayMs && age <= days * dayMs
    }

    static func ruleDefault(_ rule: Rule) -> Choices {
        var c = Choices.none
        for p in Purpose.allCases { c[p] = !rule.optIn || !rule.asks(p) }
        return c
    }

    private static func acceptedAny(_ rule: Rule, _ c: Choices) -> Bool {
        Purpose.allCases.contains { c[$0] && (!rule.optIn || rule.asks($0)) }
    }

    private static func isValid(_ s: Stored, _ rule: Rule, _ purposesVersion: Int,
                                _ reaskAcceptedVersion: Int, _ now: Int64) -> Bool {
        if s.pv != purposesVersion { return false }
        if !withinConsentAge(s, now) { return false }
        if s.cv < reaskAcceptedVersion && acceptedAny(rule, s.c) { return false }
        // A notice or a dismissal made under a notice rule never grants in an opt-in region.
        if rule.optIn && !s.optInModel && !explicit.contains(s.a) { return false }
        return true
    }

    /// The no a stored choice carries for a purpose, whatever its age.
    private static func storedNo(_ s: Stored?, _ flag: Bool?, _ p: Purpose) -> Bool {
        guard let s = s else { return false }
        if let flag = flag { return flag }
        return !s.optInModel && (s.a == "reject_all" || s.a == "withdraw" || s.a == "custom")
            && !s.c[p]
    }

    /// What is granted, less what is refused.
    public static func lessRefused(_ c: Choices, _ rule: Rule, gpc: Bool, noAds: Bool,
                                   noMeasuring: Bool) -> Choices {
        c.with(.marketing, c[.marketing] && !gpc && !(noAds && !rule.optIn))
            .with(.analytics, c[.analytics] && !noMeasuring)
    }

    public static func decide(rule: Rule, declared: [Purpose], purposesVersion: Int,
                              reaskAcceptedVersion: Int, measuringSold: Bool, stored: Stored?,
                              now: Int64, gpc: Bool) -> Decision {
        let asking = rule.optIn ? declared.filter { rule.asks($0) } : []
        let sold = rule.gpc && measuringSold
        let valid = stored.flatMap {
            isValid($0, rule, purposesVersion, reaskAcceptedVersion, now) ? $0 : nil
        }
        let noAds = storedNo(stored, stored?.n, .marketing)
        let noSold = storedNo(stored, stored?.s, .analytics)
        let noMeasuring = sold && (gpc || noSold)
        let granted = lessRefused(valid?.c ?? ruleDefault(rule), rule, gpc: gpc, noAds: noAds,
                                  noMeasuring: noMeasuring)
        let ask: Decision.Ask = declared.isEmpty || valid != nil ? .none
            : !asking.isEmpty ? .first : .notice
        return Decision(asking: asking, valid: valid, noAds: noAds, noSold: noSold, sold: sold,
                        granted: granted, ask: ask)
    }
}
