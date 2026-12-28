/// The data the kit reads from the parity file at run time: its screens, rows and strict rule.
public struct Parity: Sendable {
    public struct Element: Sendable {
        public let element: String
        public let keys: [String]
        public let when: String

        public var id: String { element + "#" + (keys.first ?? "") }
    }

    public struct Button: Sendable {
        public let key: String
        public let action: String
    }

    public let strictRule: Rule
    private let screens: [String: [Element]]
    private let rows: [String: [Button]]

    public init?(_ text: String) {
        guard let o = JSON.parse(text),
              let strict = Rule(json: o["strictRule"]),
              let list = o["screens"]?.array,
              let rows = o["rows"]?.object
        else { return nil }
        var screens: [String: [Element]] = [:]
        for s in list {
            guard let id = s["id"]?.string, let elements = s["elements"]?.array else { return nil }
            screens[id] = elements.map {
                Element(element: $0["element"]?.string ?? "", keys: $0["keys"]?.strings ?? [],
                        when: $0["when"]?.string ?? "")
            }
        }
        strictRule = strict
        self.screens = screens
        self.rows = rows.mapValues { a in
            (a.array ?? []).map {
                Button(key: $0["key"]?.string ?? "", action: $0["action"]?.string ?? "")
            }
        }
    }

    public func screen(_ id: String) -> [Element] { screens[id] ?? [] }

    public func row(_ screen: String) -> [Button] { rows[screen] ?? [] }
}
