#if canImport(UIKit)
import SwiftUI
import UIKit

extension UIColor {
    convenience init(argb: UInt32) {
        self.init(red: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255,
                  blue: CGFloat(argb & 0xFF) / 255, alpha: CGFloat((argb >> 24) & 0xFF) / 255)
    }
}

/// Sizes, colours and type, light or dark.
struct Theme {
    let dark: Bool
    let rtl: Bool
    let traits: UITraitCollection

    /// `ground` is the member's choice, `light` or `dark`; anything else follows the phone or app.
    init(ground: String, scheme: ColorScheme, rtl: Bool, traits: UITraitCollection) {
        dark = ground == "dark" || (ground != "light" && scheme == .dark)
        self.rtl = rtl
        self.traits = traits
    }

    var ground: Color { Color(uiColor: UIColor(argb: dark ? Look.groundDark : Look.groundLight)) }
    var uiInk: UIColor { UIColor(argb: dark ? Look.inkDark : Look.inkLight) }
    var uiText: UIColor { UIColor(argb: dark ? Look.textDark : Look.textLight) }
    var ink: Color { Color(uiColor: uiInk) }
    var text: Color { Color(uiColor: uiText) }
    var invert: Color { Color(uiColor: UIColor(argb: dark ? Look.invertDark : Look.invertLight)) }
    var rim: Color { Color(uiColor: UIColor(argb: dark ? Look.rimDark : Look.rimLight)) }
    var edge: Color { Color(uiColor: UIColor(argb: dark ? Look.edgeDark : Look.edgeLight)) }
    var low: Color { Color(uiColor: UIColor(argb: dark ? Look.lowDark : Look.lowLight)) }
    var sheen: Double { Double(dark ? Look.sheenDark : Look.sheenLight) }
    var buttonFill: Color {
        Color(uiColor: UIColor(argb: dark ? Look.buttonFillDark : Look.buttonFillLight))
    }
    var ring: Double { Double(dark ? Look.outlineDark : Look.outlineLight) }

    /// The system font at the phone's text size; `em` is a share of the card's size.
    func font(_ em: CGFloat = 1, semibold: Bool = false) -> UIFont {
        UIFontMetrics(forTextStyle: .body).scaledFont(
            for: .systemFont(ofSize: Look.textSize * em, weight: semibold ? .semibold : .regular),
            compatibleWith: traits)
    }

    /// The room between two lines so that they are `leading` times the text's size apart.
    func spacing(_ font: UIFont, _ leading: CGFloat) -> CGFloat {
        max(0, font.pointSize * leading - font.lineHeight)
    }
}
#endif
