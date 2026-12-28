#if canImport(UIKit)
import ConsentKitCore
import SwiftUI
import UIKit

/// The first screen or the notice, drawn element by element from the parity file's list.
struct BannerCard: View {
    let banner: Banner
    let model: ScreenModel
    let press: Press
    let theme: Theme
    let space: CGSize

    private var names: [String] {
        banner.elements.map { String($0.prefix { $0 != "#" }) }
    }

    private var pieces: [Paragraph.Piece] {
        var out = [Paragraph.Piece(words: banner.lead)]
        if banner.kind == .first {
            // A short name stays on one line; a long one wraps like the words around it.
            let name = banner.settings.count > 20
                ? banner.settings
                : banner.settings.replacingOccurrences(of: " ", with: "\u{a0}")
            out.append(Paragraph.Piece(words: name, address: "consent:choices"))
            out.append(Paragraph.Piece(words: banner.end))
        }
        for name in names {
            if name == "Do Not Sell or Share, a sentence", let words = banner.doNotSell {
                out.append(Paragraph.Piece(words: Look.linkGap))
                out.append(Paragraph.Piece(words: words, address: "consent:do-not-sell"))
                out.append(Paragraph.Piece(words: "\u{2060}" + banner.stop))
            }
            if name == "the policy link, a sentence", let policy = banner.policy,
               let url = policy.url {
                out.append(Paragraph.Piece(words: Look.linkGap))
                out.append(Paragraph.Piece(words: policy.label, address: url, policy: true))
                out.append(Paragraph.Piece(words: "\u{2060}" + banner.stop))
            }
        }
        return out
    }

    private var buttons: [Choice] {
        var actions = banner.buttons.makeIterator()
        return names.filter(ElementNames.bannerButtons.contains).compactMap { _ -> Choice? in
            guard let a = actions.next() else { return nil }
            return Choice(id: a.action, label: a.label,
                          icon: banner.californiaIcon && a.action == "choose") {
                if a.action == "choose" {
                    press.openChoices(marketingFirst: false)
                } else {
                    press.choose(banner.drawn, a.action, custom: nil, press: nil)
                }
            }
        }
    }

    var body: some View {
        CardView(model: model, theme: theme, space: space, middle: banner.middle,
                 choices: false) { width in
            VStack(spacing: 0) {
                // Named for a screen reader only: the words below say what the card is.
                Color.clear
                    .frame(width: width, height: 1)
                    .accessibilityElement()
                    .accessibilityLabel(banner.label)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("consent-heading")
                Paragraph(pieces: pieces, width: width, theme: theme, identifier: "words") {
                    address in
                    switch address {
                    case "consent:choices": press.openChoices(marketingFirst: false)
                    case "consent:do-not-sell": press.openChoices(marketingFirst: true)
                    default: press.openLink(address)
                    }
                }
                .sized
                ButtonRow(choices: buttons, width: width, theme: theme)
                    .padding(.top, Look.rowMargin[0])
                    .padding(.bottom, Look.rowMargin[2])
            }
        }
        // Read as one card, the title first.
        .accessibilityElement(children: .contain)
    }
}
#endif
