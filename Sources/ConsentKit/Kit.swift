import Foundation

/// The kit's own files.
enum Kit {
    static func resource(_ name: String) -> String? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
            return nil
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}
