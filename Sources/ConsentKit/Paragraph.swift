#if canImport(UIKit)
import SwiftUI
import UIKit

/// Words with links inside them. The policy link stays on one line where it fits on one, and where
/// it starts a line under another link it stands at least 28 points below it.
struct Paragraph: UIViewRepresentable {
    /// One piece of a paragraph: words, or words that are a link.
    struct Piece {
        let words: String
        var address: String?
        var policy = false
    }

    let pieces: [Piece]
    let width: CGFloat
    let theme: Theme
    var em: CGFloat = 1
    let identifier: String
    let press: (String) -> Void

    final class Coordinator: NSObject, UITextViewDelegate, NSLayoutManagerDelegate {
        var spacing: CGFloat = 0
        var extra: CGFloat = 0
        /// Where the policy link's words start, in characters.
        var policyAt: Int?
        var press: (String) -> Void = { _ in }

        func layoutManager(_ layoutManager: NSLayoutManager,
                           lineSpacingAfterGlyphAt glyphIndex: Int,
                           withProposedLineFragmentRect rect: CGRect) -> CGFloat {
            guard let policyAt = policyAt else { return spacing }
            return layoutManager.characterIndexForGlyph(at: glyphIndex) + 1 == policyAt
                ? spacing + extra : spacing
        }

        func textView(_ textView: UITextView, shouldInteractWith address: URL,
                      in characterRange: NSRange,
                      interaction: UITextItemInteraction) -> Bool {
            if interaction == .invokeDefaultAction { press(address.absoluteString) }
            return false
        }

        @available(iOS 17.0, *)
        func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem,
                      defaultAction: UIAction) -> UIAction? {
            guard case .link(let address) = textItem.content else { return defaultAction }
            return UIAction { [weak self] _ in self?.press(address.absoluteString) }
        }

        /// No menu on a long press: a link here does one thing.
        @available(iOS 17.0, *)
        func textView(_ textView: UITextView, menuConfigurationFor textItem: UITextItem,
                      defaultMenu: UIMenu) -> UITextItem.MenuConfiguration? {
            nil
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let view = Paragraph.blank()
        fill(view, context.coordinator)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        fill(view, context.coordinator)
    }

    @available(iOS 16.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView,
                      context: Context) -> CGSize? {
        CGSize(width: width, height: height)
    }

    private static func blank() -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isScrollEnabled = false
        view.isSelectable = true
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        // The fonts come from the system's text styles, so they follow the phone's size.
        view.adjustsFontForContentSizeCategory = true
        view.dataDetectorTypes = []
        // A text view that does not scroll asks for one long line; the card's width must win.
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        // Asked for at once, so the view lays its text out the way the spacing rule needs.
        _ = view.layoutManager
        return view
    }

    private func fill(_ view: UITextView, _ coordinator: Coordinator) {
        let font = theme.font(em)
        coordinator.spacing = theme.spacing(font, Look.textLeading)
        coordinator.extra = max(0, Look.policyPhoneGap - font.lineHeight - coordinator.spacing)
        coordinator.press = press
        let (text, policyAt) = attributed(font)
        coordinator.policyAt = policyAt
        view.layoutManager.delegate = coordinator
        view.delegate = coordinator
        view.linkTextAttributes = [
            .foregroundColor: theme.uiText,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .underlineColor: theme.uiInk.withAlphaComponent(Look.underlineAlpha),
        ]
        view.attributedText = text
        view.accessibilityIdentifier = identifier
    }

    private func attributed(_ font: UIFont) -> (NSAttributedString, Int?) {
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = theme.rtl ? .rightToLeft : .leftToRight
        style.alignment = .natural
        let base: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: theme.uiText, .paragraphStyle: style,
        ]
        let out = NSMutableAttributedString()
        var policyAt: Int?
        var settingsSeen = false
        for (index, piece) in pieces.enumerated() {
            var attributes = base
            if let address = piece.address, let url = URL(string: address) {
                attributes[.link] = url
                if piece.policy && settingsSeen { policyAt = out.length }
                if address == "consent:choices" { settingsSeen = true }
            }
            // The full stop after the link can't leave its last word, so it counts.
            let after = index + 1 < pieces.count ? pieces[index + 1].words : ""
            let words = piece.policy ? whole(piece.words, before: after, font) : piece.words
            out.append(NSAttributedString(string: words, attributes: attributes))
        }
        return (out, policyAt)
    }

    /// A link's words bound together, so that they move down whole. Words wider than a line are
    /// left to wrap.
    private func whole(_ words: String, before after: String, _ font: UIFont) -> String {
        let taken = ((words + after) as NSString).size(withAttributes: [.font: font]).width
        return taken <= width ? words.replacingOccurrences(of: " ", with: "\u{a0}") : words
    }

    /// The height the words take at this width.
    var height: CGFloat {
        let coordinator = Coordinator()
        let view = Paragraph.blank()
        fill(view, coordinator)
        // The delegate is held weakly, so it has to live until the view is measured.
        let size = withExtendedLifetime(coordinator) {
            view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        }
        return size.height.rounded(.up)
    }

    /// The words at their own size in the card.
    var sized: some View {
        frame(width: width, height: height)
    }
}
#endif
