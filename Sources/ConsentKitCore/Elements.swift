/// Which of a screen's elements are drawn: the website's `shownElements`, ported.
public enum Elements {
    public struct Input: Sendable {
        public var rule: Rule
        public var purposes: [Purpose]
        public var policyUrl: String?
        public var ownReopenLink: Bool
        public var measuringSold: Bool
        /// How many companies are named; 0 when none.
        public var recipients: Int
        /// `us`, `other` or `nil`.
        public var abroad: String?
        /// The answer says that data processed elsewhere is to be said.
        public var elsewhere: Bool
        /// An app has no privacy signal; only the shared cases set it.
        public var gpc: Bool

        public init(rule: Rule, purposes: [Purpose], policyUrl: String?, ownReopenLink: Bool,
                    measuringSold: Bool, recipients: Int, abroad: String?, gpc: Bool = false,
                    elsewhere: Bool = false) {
            self.rule = rule
            self.purposes = purposes
            self.policyUrl = policyUrl
            self.ownReopenLink = ownReopenLink
            self.measuringSold = measuringSold
            self.recipients = recipients
            self.abroad = abroad
            self.gpc = gpc
            self.elsewhere = elsewhere
        }
    }

    /// `nil` for a condition this kit doesn't know.
    static func holds(_ when: String, _ i: Input) -> Bool? {
        switch when {
        case "always": return true
        case "rule.usLinks": return i.rule.usLinks
        case "rule.usLinks && config.ownReopenLink": return i.rule.usLinks && i.ownReopenLink
        case "rule.usLinks && !config.ownReopenLink": return i.rule.usLinks && !i.ownReopenLink
        case "config.policyUrl": return i.policyUrl != nil
        case "privacy signal": return i.gpc
        case "running purposes": return !Words.runningUnasked(i.purposes, i.rule).isEmpty
        case "config.recipients": return i.recipients > 0
        case "rule.texts === eu": return i.rule.texts == "eu"
        case "rule.texts === eu && config.recipients":
            return i.rule.texts == "eu" && i.recipients > 0
        case "data.elsewhere && config.recipients": return i.elsewhere && i.recipients > 0
        case "saysProfiles(rule.id, config.purposes)":
            return Words.saysProfiles(i.rule.id, i.purposes)
        case "saysKept(rule.id)": return Words.saysKept(i.rule.id)
        case "saysUses(rule.id, purpose)":
            // Listed once when any declared purpose says it; drawn under each such switch.
            return i.purposes.contains { Words.saysUses(i.rule.id, $0) }
        case "rule.texts === us && (config.purposes has marketing || config.measuringSold)":
            return Words.saysSale(i.rule.texts, i.purposes, i.measuringSold)
        default: return nil
        }
    }

    /// `nil` when the screen names a condition this kit doesn't know: it is then not drawn at all,
    /// and nothing is allowed by it.
    public static func shown(_ parity: Parity, _ screen: String, _ i: Input) -> [String]? {
        var out: [String] = []
        for e in parity.screen(screen) {
            guard let holds = holds(e.when, i) else { return nil }
            if !holds { continue }
            if e.keys.first?.hasPrefix("recipients.abroad") == true
                && (i.recipients == 0 || i.abroad == nil) {
                continue
            }
            // It ends the same paragraph, and only where the sentence on the EEA does not.
            if e.keys.first?.hasPrefix("recipients.elsewhere") == true
                && i.rule.texts == "eu" && i.abroad != nil {
                continue
            }
            out.append(e.id)
        }
        return out
    }
}
