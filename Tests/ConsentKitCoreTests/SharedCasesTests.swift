import Foundation
import XCTest
@testable import ConsentKitCore

/// The cases the website and both kits answer alike (`parity/cases.json`). A failure here is a kit
/// that asks too often, too rarely, or draws something else.
final class SharedCasesTests: XCTestCase {
    private let cases = Files.json("parity/cases.json")
    private let words = Files.json("parity/app-words.json")

    func testTheCopiesAreTheOnesTheirHashesName() throws {
        #if os(Linux)
        for name in ["cases.json", "kit-parity.json", "app-words.json"] {
            let want = Files.text("parity/\(name).sha256").split(separator: " ")[0]
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/sha256sum")
            p.arguments = [Files.root.appendingPathComponent("parity/\(name)").path]
            let out = Pipe()
            p.standardOutput = out
            try p.run()
            p.waitUntilExit()
            let got = String(decoding: out.fileHandleForReading.readDataToEndOfFile(),
                             as: UTF8.self).split(separator: " ")[0]
            XCTAssertEqual(String(got), want.trimmingCharacters(in: .whitespacesAndNewlines), name)
        }
        #endif
        XCTAssertEqual(Files.text("parity/kit-parity.json"),
                       Files.text("Sources/ConsentKit/Resources/consentkit_parity.json"))
        XCTAssertEqual(Files.text("parity/app-words.json"),
                       Files.text("Sources/ConsentKit/Resources/consentkit_words.json"))
    }

    private func purposes(_ a: JSON?) -> [Purpose] {
        a!.strings!.map { Purpose(rawValue: $0)! }
    }

    /// The website may hold a choice in two places; a phone keeps one, the newest.
    private func newest(_ all: JSON?) -> Stored? {
        var newest: Stored?
        for o in all!.array! {
            let s = Stored(json: o)
            XCTAssertNotNil(s, "a stored choice the kit can't read")
            if let s = s, newest == nil || s.at > newest!.at { newest = s }
        }
        return newest
    }

    private func assertChoices(_ want: JSON?, _ got: Choices, _ name: String) {
        for p in Purpose.allCases {
            XCTAssertEqual(want?[p.key]?.bool, got[p], "\(name) \(p.key)")
        }
    }

    private func decide(_ c: JSON, _ rule: Rule, gpc: Bool) -> Decide.Decision {
        let config = c["config"]!
        return Decide.decide(
            rule: rule, declared: purposes(config["purposes"]),
            purposesVersion: config["purposesVersion"]!.int!,
            reaskAcceptedVersion: config["reaskAcceptedVersion"]!.int!,
            measuringSold: config["measuringSold"]?.bool ?? false, stored: newest(c["stored"]),
            now: Int64(c["now"]!.number!), gpc: gpc,
            optInDays: c["days"]?.int ?? Decide.consentOptInDays)
    }

    func testWhetherToAsk() {
        let all = cases["cases"]!.array!
        XCTAssertGreaterThanOrEqual(all.count, 30)
        for c in all {
            let name = c["name"]!.string!
            let rule = Rule(json: c["rule"])!
            let d = decide(c, rule, gpc: c["gpc"]!.bool!)
            let e = c["expect"]!
            XCTAssertEqual(e["ask"]!.string!, d.ask.rawValue, name)
            assertChoices(e["allowed"], d.granted, name)
            XCTAssertEqual(e["noAds"]!.bool!, d.noAds, name)
            XCTAssertEqual(e["noSold"]!.bool!, d.noSold, name)
            XCTAssertEqual(e["language"]!.string!,
                           Words.pickLanguage(c["config"]!["languages"]!.strings!,
                                              c["visitor"]!.strings!, ruleId: rule.id), name)
        }
    }

    func testWhatAPressStores() {
        let all = cases["choose"]!.array!
        XCTAssertGreaterThanOrEqual(all.count, 12)
        for c in all {
            let name = c["name"]!.string!
            let rule = Rule(json: c["rule"])!
            let d = decide(c, rule, gpc: false)
            let o = Choosing.afterChoice(
                c["action"]!.string!, custom: Choices(json: c["custom"]), press: c["press"]?.string,
                rule: rule, declared: purposes(c["config"]!["purposes"]), granted: d.granted,
                noAds: d.noAds, noSold: d.noSold, sold: d.sold, previous: d.valid?.c)
            let e = c["expect"]!
            XCTAssertEqual(e["action"]!.string!, o.action, name)
            assertChoices(e["choices"], o.choices, name)
            XCTAssertEqual(e["noAds"]!.bool!, o.noAds, name)
            XCTAssertEqual(e["noSold"]!.bool!, o.noSold, name)
        }
    }

    func testWhichElementsAScreenShows() {
        for c in cases["elements"]!.array! {
            let config = c["config"]!
            let r = config["recipients"]
            let input = Elements.Input(
                rule: Rule(json: c["rule"])!, purposes: purposes(config["purposes"]),
                policyUrl: config["policyUrl"]?.string,
                ownReopenLink: config["ownReopenLink"]!.bool!,
                measuringSold: config["measuringSold"]?.bool ?? false,
                recipients: r?["names"]?.array?.count ?? 0, abroad: r?["abroad"]?.string,
                gpc: c["gpc"]!.bool!, elsewhere: c["elsewhere"]?.bool ?? false)
            XCTAssertEqual(c["expect"]!.strings!,
                           Elements.shown(Files.parity, c["screen"]!.string!, input),
                           c["name"]!.string!)
        }
    }

    /// A case's companies, as a banner's settings hold them; `nil` where it has none.
    private func recipients(_ c: JSON) -> Config.Recipients? {
        guard let r = c["recipients"], r.object != nil else { return nil }
        return Config.Recipients(names: r["names"]!.strings!, count: r["count"]!.int!,
                                 abroad: r["abroad"]?.string, links: [])
    }

    func testTheScreensWords() {
        let all = cases["appWords"]!.array!
        XCTAssertGreaterThanOrEqual(all.count, 7)
        for c in all {
            let name = c["name"]!.string!
            let lang = c["lang"]!.string!
            let rule = Rule(json: c["rule"])!
            let strings = words["languages"]![lang]!["strings"]!.object!.compactMapValues {
                $0.string
            }
            let w = Words(strings: strings, lang: lang, hash: "", usLinks: rule.usLinks)
            let declared = purposes(c["purposes"])
            let asking = purposes(c["asking"])
            let scripts = c["scripts"]!.array!.map {
                Config.Script(name: "x", purpose: $0["purpose"]!.string!,
                              google: $0["google"]?.bool ?? false)
            }
            let running = Words.runningUnasked(declared, rule)
            let first = w.firstWords("Shop",
                                     running: running.isEmpty ? nil
                                         : w.purposeList(running, scripts),
                                     asking: w.purposeList(asking, scripts),
                                     receives: rule.texts == "eu"
                                         ? w.receivesWords(recipients(c)) : nil)
            for (key, want) in c["expect"]!.object! {
                let got: String
                switch key {
                case "lead": got = first.0
                case "end": got = first.1
                case "settings":
                    got = w.settings(usLinks: rule.usLinks,
                                     ownReopenLink: c["ownReopenLink"]!.bool!)
                case "notice":
                    got = w.noticeWords("Shop", w.purposeList(declared, scripts),
                                        sale: Words.saysSale(rule.texts, declared,
                                                             c["measuringSold"]!.bool!))
                case "stop": got = w.fullStop
                case "title": got = w.t("title", ["name": "Shop"])
                default:
                    XCTFail("a word this test doesn't know: \(key)")
                    continue
                }
                XCTAssertEqual(want.string, got, "\(name) \(key)")
            }
        }
    }
}
