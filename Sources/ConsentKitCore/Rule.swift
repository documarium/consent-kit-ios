/// How a place wants to be asked.
public struct Rule: Equatable, Sendable {
    public let id: String
    /// `opt-in`: nothing until a yes. Otherwise a notice.
    public let optIn: Bool
    private let asked: Set<Purpose>
    public let gpc: Bool
    public let usLinks: Bool
    public let texts: String

    /// Whether this purpose is asked about, rather than noticed.
    public func asks(_ p: Purpose) -> Bool { asked.contains(p) }

    /// `nil` when the shape is wrong.
    public init?(json o: JSON?) {
        guard let o = o,
              let id = o["id"]?.string,
              let model = o["model"]?.string, model == "opt-in" || model == "notice",
              let per = o["perPurpose"]?.object,
              let gpc = o["gpc"]?.bool,
              let usLinks = o["usLinks"]?.bool,
              let texts = o["texts"]?.string
        else { return nil }
        var asked = Set<Purpose>()
        for p in Purpose.allCases {
            switch per[p.key]?.string {
            case "ask": asked.insert(p)
            case "notice": break
            default: return nil
            }
        }
        self.id = id
        self.optIn = model == "opt-in"
        self.asked = asked
        self.gpc = gpc
        self.usLinks = usLinks
        self.texts = texts
    }
}
