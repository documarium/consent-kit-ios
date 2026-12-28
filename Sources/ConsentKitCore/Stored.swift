/// The choice kept on the phone: the website cookie's own shape.
public struct Stored: Equatable, Sendable {
    public let id: String
    public let c: Choices
    /// `accept_all`, `reject_all`, `custom`, `withdraw` or `notice_ok`.
    public let a: String
    public let optInModel: Bool
    /// Milliseconds since 1970.
    public let at: Int64
    public let cv: Int
    public let pv: Int
    public let rv: Int
    /// A no to advertising that outlives its choice; `nil` when not written.
    public let n: Bool?
    /// The same for measuring that is sold.
    public let s: Bool?

    public init(id: String, c: Choices, a: String, optInModel: Bool, at: Int64, cv: Int, pv: Int,
                rv: Int, n: Bool?, s: Bool?) {
        self.id = id
        self.c = c
        self.a = a
        self.optInModel = optInModel
        self.at = at
        self.cv = cv
        self.pv = pv
        self.rv = rv
        self.n = n
        self.s = s
    }

    public var json: JSON {
        var o: [String: JSON] = [
            "v": .number(1), "id": .string(id), "c": c.json, "a": .string(a),
            "m": .string(optInModel ? "opt-in" : "notice"), "at": .number(Double(at)),
            "cv": .number(Double(cv)), "pv": .number(Double(pv)), "rv": .number(Double(rv)),
        ]
        if let n = n { o["n"] = .number(n ? 1 : 0) }
        if let s = s { o["s"] = .number(s ? 1 : 0) }
        return .object(o)
    }

    /// `nil` for anything that is not a whole stored choice.
    public init?(json o: JSON?) {
        guard let o = o, o["v"]?.number == 1,
              let c = Choices(json: o["c"]),
              let id = o["id"]?.string,
              let a = o["a"]?.string,
              let m = o["m"]?.string, m == "opt-in" || m == "notice",
              let at = o["at"]?.number, abs(at) < 9_007_199_254_740_992,
              let cv = o["cv"]?.int,
              let pv = o["pv"]?.int
        else { return nil }
        self.init(id: id, c: c, a: a, optInModel: m == "opt-in", at: Int64(at), cv: cv, pv: pv,
                  rv: o["rv"]?.int ?? 0,
                  n: o["n"].map { $0.number == 1 },
                  s: o["s"].map { $0.number == 1 })
    }
}
