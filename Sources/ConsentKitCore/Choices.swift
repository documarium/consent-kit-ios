/// A yes or a no for each purpose.
public struct Choices: Equatable, Sendable, CustomStringConvertible {
    private var on: Set<Purpose>

    public static let none = Choices(on: [])

    private init(on: Set<Purpose>) {
        self.on = on
    }

    public init(functional: Bool, analytics: Bool, marketing: Bool) {
        var on = Set<Purpose>()
        if functional { on.insert(.functional) }
        if analytics { on.insert(.analytics) }
        if marketing { on.insert(.marketing) }
        self.on = on
    }

    public subscript(_ p: Purpose) -> Bool {
        get { on.contains(p) }
        set {
            if newValue { on.insert(p) } else { on.remove(p) }
        }
    }

    public func with(_ p: Purpose, _ value: Bool) -> Choices {
        var next = self
        next[p] = value
        return next
    }

    public var any: Bool { !on.isEmpty }

    public var json: JSON {
        var o: [String: JSON] = [:]
        for p in Purpose.allCases { o[p.key] = .bool(self[p]) }
        return .object(o)
    }

    /// All three, each a boolean, or `nil`.
    public init?(json o: JSON?) {
        guard let o = o?.object else { return nil }
        var on = Set<Purpose>()
        for p in Purpose.allCases {
            guard let v = o[p.key]?.bool else { return nil }
            if v { on.insert(p) }
        }
        self.on = on
    }

    public var description: String {
        "functional=\(self[.functional]) analytics=\(self[.analytics]) marketing=\(self[.marketing])"
    }
}
