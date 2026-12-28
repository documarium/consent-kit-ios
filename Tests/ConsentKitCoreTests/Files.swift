import Foundation
import XCTest
@testable import ConsentKitCore

/// The files the tests read, from the repository's root and the test resources.
enum Files {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func text(_ path: String) -> String {
        // A test that cannot read its file has nothing to say.
        try! String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    static func json(_ path: String) -> JSON { JSON.parse(text(path))! }

    static func resource(_ name: String) -> String {
        text("Tests/ConsentKitCoreTests/Resources/" + name)
    }

    static let parity = Parity(text("parity/kit-parity.json"))!
}
