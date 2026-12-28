/// An address becomes a link only when it is a plain `https:` one, with no name or password.
public enum Links {
    public static func safe(_ url: String?) -> String? {
        guard let url = url, url.lowercased().hasPrefix("https://") else { return nil }
        if url.unicodeScalars.contains(where: { $0.value <= 32 }) { return nil }
        let rest = url.dropFirst("https://".count)
        let authority = rest.prefix { !"/?#\\".contains($0) }
        if authority.isEmpty || authority.contains("@") { return nil }
        return url
    }
}
