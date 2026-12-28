import ConsentKitCore
import Foundation
import XCTest

@testable import ConsentKit

final class ElementNamesTests: XCTestCase {
    func testEveryElementOfTheParityFileIsDrawn() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let parity = try XCTUnwrap(Parity(try String(
            contentsOf: root.appendingPathComponent("parity/kit-parity.json"), encoding: .utf8)))
        let banner = ElementNames.bannerWords.union(ElementNames.bannerButtons)
            .union(ElementNames.notInApps)
        for (screen, drawn) in [("first", banner), ("notice", banner),
                                ("choices", ElementNames.choices)] {
            let elements = parity.screen(screen)
            XCTAssertFalse(elements.isEmpty, screen)
            for element in elements {
                let name = String(element.id.prefix { $0 != "#" })
                XCTAssertTrue(drawn.contains(name), "\(screen): \(name)")
            }
        }
    }
}
