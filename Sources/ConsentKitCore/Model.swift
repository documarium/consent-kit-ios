/// The settings a screen was drawn with, which its record names.
public struct Drawn: Sendable {
    public let rule: Rule
    /// `answer`, or `default` when we had none.
    public let ruleFrom: String
    public let config: Config
    public let lang: String
    public let wordsHash: String
    /// The answer says that data processed elsewhere is to be said.
    public var elsewhere = false
    /// How many days a choice made under an opt-in rule is kept here.
    public var optInDays = Decide.consentOptInDays
}

public struct Action: Sendable {
    public let action: String
    public let label: String
}

public struct Link: Sendable {
    public let label: String
    /// `nil` for a company named without a page.
    public let url: String?
}

/// The first screen or the notice.
public struct Banner: Sendable {
    public enum Kind: String, Sendable { case first, notice }

    public let drawn: Drawn
    public let kind: Kind
    public let rightToLeft: Bool
    public var middle = false
    public let elements: [String]
    /// Read by a screen reader: the first screen's title, or the notice's name.
    public var label = ""
    /// First screen: up to the settings link. Notice: the whole sentence.
    public var lead = ""
    /// First screen: the settings link's own words.
    public var settings = ""
    /// First screen: after the settings link.
    public var end = ""
    /// Notice under a US rule with the app's own settings link.
    public var doNotSell: String?
    public var policy: Link?
    public var stop = ""
    public var buttons: [Action] = []
    /// California's icon stands on the choices button.
    public var californiaIcon = false
}

public struct PurposeRow: Sendable {
    public let purpose: Purpose
    public let title: String
    public let text: String
    /// What data this purpose's tools use; `nil` where the law doesn't ask for it.
    public let uses: String?
    public let usedBy: String?
    public let checked: Bool
}

/// The window with the choices.
public struct ChoicesWindow: Sendable {
    public let drawn: Drawn
    public let rightToLeft: Bool
    public let elements: [String]
    public var title = ""
    public var close = ""
    public var intro = ""
    /// That tools can build a profile; `nil` where the law doesn't ask for it.
    public var profiles: String?
    public var doNotSell: String?
    public var limitText: String?
    public var limit: Link?
    public var purposes: [PurposeRow] = []
    /// The right Do Not Sell or Share is for, said above it.
    public var doNotSellRight: String?
    public var recipientsBefore = ""
    public var recipients: [Link] = []
    public var recipientsSeparator = ""
    public var recipientsAfter = ""
    public var buttons: [Action] = []
    public var consentId: String?
    public var policy: Link?
}
