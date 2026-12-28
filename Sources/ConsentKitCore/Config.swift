/// The app's settings, as the answer carries them. Keys the kit doesn't read are ignored.
public struct Config: Sendable {
    public struct Script: Sendable {
        public let name: String
        public let purpose: String
        public let google: Bool

        public init(name: String, purpose: String, google: Bool) {
            self.name = name
            self.purpose = purpose
            self.google = google
        }
    }

    /// Who receives data when everything is allowed.
    public struct Recipients: Sendable {
        public let names: [String]
        public let count: Int
        /// `us`, `other`, or `nil` for no.
        public let abroad: String?
        public let links: [String]
    }

    public let key: String
    public let name: String
    public let policyUrl: String?
    public let languages: [String]
    /// `light`, `dark` or `auto`: the member's choice of card.
    public let ground: String
    public let ownReopenLink: Bool
    public let configVersion: Int
    public let purposesVersion: Int
    public let reaskAcceptedVersion: Int
    public let ruleTableVersion: String
    public let purposes: [Purpose]
    public let scripts: [Script]
    public let textVersion: String
    public let policyCopy: Int?
    public let measuringSold: Bool
    public let recipients: Recipients?
    /// Set when the config has a `limit` object; its address may still be `nil`.
    public let hasLimit: Bool
    public let limitUrl: String?

    /// `nil` when a key the kit needs is missing or of another type.
    public init?(json o: JSON?) {
        guard let o = o,
              let key = o["key"]?.string,
              let name = o["name"]?.string,
              let policy = o["policyUrl"], policy == .null || policy.string != nil,
              let languages = o["languages"]?.strings,
              let own = o["ownReopenLink"]?.bool,
              let configVersion = o["configVersion"]?.int,
              let purposesVersion = o["purposesVersion"]?.int,
              let reask = o["reaskAcceptedVersion"]?.int,
              let ruleTableVersion = o["ruleTableVersion"]?.string,
              let textVersion = o["textVersion"]?.string,
              let declared = o["purposes"]?.strings,
              let scripts = o["scripts"]?.array
        else { return nil }
        var purposes: [Purpose] = []
        for s in declared {
            guard let p = Purpose(rawValue: s) else { return nil }
            purposes.append(p)
        }
        var list: [Script] = []
        for s in scripts {
            guard let scriptName = s["name"]?.string, let purpose = s["purpose"]?.string else {
                return nil
            }
            list.append(Script(name: scriptName, purpose: purpose,
                               google: s["google"]?.bool ?? false))
        }
        if let r = o["recipients"], r.object != nil {
            guard let names = r["names"]?.strings, let count = r["count"]?.int else { return nil }
            let abroad = r["abroad"]?.string
            recipients = Recipients(names: names, count: count,
                                    abroad: abroad == "us" || abroad == "other" ? abroad : nil,
                                    links: o["recipientLinks"]?.strings ?? [])
        } else {
            recipients = nil
        }
        let limit = o["limit"]
        hasLimit = limit?.object != nil
        limitUrl = limit?["url"]?.string
        self.key = key
        self.name = name
        self.policyUrl = policy.string
        self.languages = languages
        self.ground = o["ground"]?.string ?? "auto"
        self.ownReopenLink = own
        self.configVersion = configVersion
        self.purposesVersion = purposesVersion
        self.reaskAcceptedVersion = reask
        self.ruleTableVersion = ruleTableVersion
        self.textVersion = textVersion
        self.purposes = purposes
        self.scripts = list
        self.policyCopy = o["policyCopy"]?.int
        self.measuringSold = o["measuringSold"]?.bool ?? false
    }
}
