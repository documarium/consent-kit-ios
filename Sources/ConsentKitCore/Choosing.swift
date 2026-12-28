/// What a press on the banner stores: the website's `choicesFor`, its lasting noes and its
/// `afterChoice`, ported and held to the `choose` cases. An app has no privacy signal.
public enum Choosing {
    public struct Outcome: Sendable {
        public let action: String
        public let choices: Choices
        public let noAds: Bool
        public let noSold: Bool
    }

    static func choicesFor(_ action: String, _ rule: Rule, _ declared: [Purpose],
                           _ granted: Choices, _ custom: Choices?) -> Choices {
        var c = Choices.none
        for p in Purpose.allCases {
            switch action {
            case "accept_all": c[p] = !rule.optIn || declared.contains(p)
            case "reject_all": c[p] = false
            case "custom", "withdraw": c[p] = custom?[p] ?? granted[p]
            default: c[p] = granted[p]
            }
        }
        return c
    }

    /// `press` is `no-sale` for Do Not Sell or Share, else `nil`.
    static func refusedAds(_ action: String, _ choices: Choices, _ declared: [Purpose],
                           _ press: String?, _ before: Bool) -> Bool {
        if press == "no-sale" { return true }
        if !declared.contains(.marketing) { return before }
        if choices[.marketing] { return false }
        if action == "reject_all" { return true }
        return action == "custom" || action == "withdraw" || before
    }

    static func refusedSold(_ action: String, _ choices: Choices, _ before: Choices,
                            _ declared: [Purpose], _ press: String?, _ was: Bool) -> Bool {
        if press == "no-sale" || action == "reject_all" { return true }
        if !declared.contains(.analytics) { return was }
        let saved = action == "custom" || action == "withdraw"
        if choices[.analytics] {
            return was && !(action == "accept_all" || (saved && !before[.analytics]))
        }
        return was || (saved && press == nil)
    }

    /// `granted` is what is allowed now; `previous` the choice in force before this one.
    public static func afterChoice(_ action: String, custom: Choices?, press: String?, rule: Rule,
                                   declared: [Purpose], granted: Choices, noAds: Bool,
                                   noSold: Bool, sold: Bool, previous: Choices?) -> Outcome {
        let asked = choicesFor(action, rule, declared, granted, custom)
        let ads = refusedAds(action, asked, declared, press, noAds)
        let measuring = refusedSold(action, asked, granted, declared, press, noSold)
        let choices = Decide.lessRefused(asked, rule, gpc: false, noAds: ads,
                                         noMeasuring: sold && measuring)
        var named = action
        if action == "custom", let previous = previous,
           Purpose.allCases.contains(where: { previous[$0] && !choices[$0] }) {
            named = "withdraw"
        }
        return Outcome(action: named, choices: choices, noAds: ads, noSold: measuring)
    }
}
