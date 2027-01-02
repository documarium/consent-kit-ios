#if canImport(UIKit)
import ConsentKitCore
import SwiftUI
import UIKit

/// The window with the choices, drawn element by element from the parity file's list.
struct ChoicesCard: View {
    let window: ChoicesWindow
    @ObservedObject var model: ScreenModel
    let press: Press
    let theme: Theme
    let space: CGSize

    private var names: [String] {
        window.elements.map { String($0.prefix { $0 != "#" }) }
    }

    /// Each part once, in the file's order. The title's line holds the close button.
    private var parts: [String] {
        var seen = Set<String>()
        return names.filter {
            $0 != "close" && $0 != "where they may be"
                && $0 != "that data may be processed in other countries"
                && seen.insert($0).inserted
        }
    }

    var body: some View {
        CardView(model: model, theme: theme, space: space, middle: false, choices: true) { width in
            VStack(alignment: .leading, spacing: 0) {
                ForEach(parts, id: \.self) { part(named: $0, width: width) }
            }
            .frame(width: width, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { press.close() }
    }

    private func words(_ text: String, _ em: CGFloat, semibold: Bool = false,
                       leading: CGFloat = Look.textLeading) -> some View {
        let font = theme.font(em, semibold: semibold)
        return Text(text)
            .font(Font(font))
            .lineSpacing(theme.spacing(font, leading))
            .foregroundColor(theme.text)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func linked(_ pieces: [Paragraph.Piece], _ width: CGFloat,
                        _ identifier: String) -> some View {
        Paragraph(pieces: pieces, width: width, theme: theme, em: Look.smallSize,
                  identifier: identifier) { press.openLink($0) }.sized
    }

    @ViewBuilder
    private func part(named name: String, width: CGFloat) -> some View {
        switch name {
        case "title":
            title
        case "the window\u{2019}s first sentence":
            // A sentence that follows it is a paragraph's gap below, and then comes the gap.
            words(window.intro, 1)
                .padding(.bottom, window.profiles == nil ? Look.introGap : Look.paragraphGap)
                .accessibilityIdentifier("intro")
        case "after the intro: that these tools can identify the visitor or build a profile":
            words(window.profiles ?? "", Look.smallSize).padding(.bottom, Look.introGap)
                .accessibilityIdentifier("profiles")
        case "the right Do Not Sell or Share is for":
            words(window.doNotSellRight ?? "", Look.smallSize)
                .padding(.top, Look.paragraphGap)
                .accessibilityIdentifier("do-not-sell-right")
        case "Do Not Sell or Share, across the window":
            ButtonRow(choices: [Choice(id: "do-not-sell-now", label: window.doNotSell ?? "") {
                press.choose(window.drawn, "custom",
                             custom: model.granted.with(.marketing, false), press: "no-sale")
            }], width: width, theme: theme)
                .padding(.top, Look.wideMargin[0])
                .padding(.bottom, Look.wideMargin[2])
        case "the California line":
            linked(californiaLine, width, "limit").padding(.bottom, Look.introGap)
        case "a purpose: its name, its switch, its sentence, its scripts, the signal\u{2019}s lock":
            ForEach(window.purposes, id: \.purpose.rawValue) { purpose($0, width) }
        case "the companies that receive data":
            linked(recipients, width, "recipients").padding(.top, Look.paragraphGap)
        case "button":
            Held(theme: theme, margin: Look.choicesRowMargin) {
                ButtonRow(choices: buttons, width: width, theme: theme)
            }
        case "the consent ID":
            if let id = window.consentId {
                words(id, Look.smallSize)
                    .textSelection(.enabled)
                    .padding(.top, Look.idGap)
                    .accessibilityIdentifier("consent-id")
            }
        case "the policy link":
            if let policy = window.policy, let url = policy.url {
                // Drawn as the first screen's links are, which follow the phone's text size.
                // The room around it opens the link too.
                Paragraph(pieces: [Paragraph.Piece(words: policy.label, address: url)],
                          width: width, theme: theme, em: Look.linkSize,
                          identifier: "policy") { _ in press.openLink(url) }
                    .sized
                    .frame(minHeight: max(Look.linkHeight, Look.minTap))
                    .background(
                        Color.clear.contentShape(Rectangle())
                            .onTapGesture { press.openLink(url) }
                            .accessibilityHidden(true))
            }
        default:
            EmptyView()
        }
    }

    private var title: some View {
        let size = max(Look.closeSize, Look.minTap)
        return HStack(spacing: Look.topGap[1]) {
            words(window.title, Look.titleSize, semibold: true, leading: Look.titleLeading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("title")
            Button { press.close() } label: {
                Text("\u{00d7}")
                    .font(Font(theme.font(Look.closeGlyph / Look.textSize)))
                    .foregroundColor(theme.text)
                    .frame(minWidth: size, minHeight: size)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(window.close)
            .accessibilityIdentifier("close")
        }
        .padding(.trailing, Look.closeMargin[1])
    }

    private var californiaLine: [Paragraph.Piece] {
        var out = [Paragraph.Piece(words: window.limitText ?? "")]
        if let link = window.limit, let url = link.url {
            out.append(Paragraph.Piece(words: " "))
            out.append(Paragraph.Piece(words: link.label, address: url))
        }
        return out
    }

    private var recipients: [Paragraph.Piece] {
        var out = [Paragraph.Piece(words: window.recipientsBefore)]
        for (i, link) in window.recipients.enumerated() {
            if i > 0 { out.append(Paragraph.Piece(words: window.recipientsSeparator)) }
            out.append(Paragraph.Piece(words: link.label, address: link.url))
        }
        out.append(Paragraph.Piece(words: window.recipientsAfter))
        return out
    }

    private var buttons: [Choice] {
        window.buttons.map { a in
            Choice(id: a.action, label: a.label) {
                if a.action == "save" {
                    var chosen = model.granted
                    for (purpose, on) in model.switches { chosen[purpose] = on }
                    press.choose(window.drawn, "custom", custom: chosen, press: nil)
                } else {
                    press.choose(window.drawn, a.action, custom: nil, press: nil)
                }
            }
        }
    }

    private func purpose(_ row: PurposeRow, _ width: CGFloat) -> some View {
        let on = Binding<Bool>(get: { model.switches[row.purpose] ?? row.checked },
                               set: { model.switches[row.purpose] = $0 })
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(theme.ink.opacity(Double(Look.purposeRuleAlpha)))
                .frame(height: Look.purposeRuleWidth)
                .accessibilityHidden(true)
            Toggle(isOn: on) { words(row.title, 1, semibold: true) }
                .toggleStyle(KitToggle(theme: theme))
                // The stand-in a screen reader gets lies where the row is drawn: the same words,
                // and the row's height, so that they sit in the middle of it as drawn.
                .accessibilityRepresentation {
                    Toggle(isOn: on) { words(row.title, 1, semibold: true) }
                        .toggleStyle(.switch)
                        .frame(minHeight: max(Look.labelHeight, Look.minTap))
                }
                .accessibilityIdentifier("switch-\(row.purpose.key)")
                .padding(.top, Look.purposePadding[0])
            words(row.text, 1)
            if let uses = row.uses {
                words(uses, 1).accessibilityIdentifier("uses-\(row.purpose.key)")
                    .padding(.top, Look.paragraphGap)
            }
            if let used = row.usedBy {
                words(used, Look.smallSize).padding(.top, Look.smallGap)
            }
        }
        .padding(.bottom, Look.purposePadding[2])
    }
}
#endif
