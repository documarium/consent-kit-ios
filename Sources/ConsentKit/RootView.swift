#if canImport(UIKit)
import ConsentKitCore
import SwiftUI
import UIKit

struct RootView: View {
    @ObservedObject var model: ScreenModel
    let press: Press
    @Environment(\.colorScheme) private var scheme

    init(model: ScreenModel, press: Press) {
        self.model = model
        self.press = press
    }

    var body: some View {
        GeometryReader { space in
            ZStack {
                if let choices = model.choices {
                    Color(uiColor: UIColor(argb: Look.backdrop))
                        .ignoresSafeArea()
                        .accessibilityHidden(true)
                    ChoicesCard(window: choices, model: model, press: press,
                                theme: theme(choices.drawn, choices.rightToLeft),
                                space: space.size)
                } else if let banner = model.banner {
                    BannerCard(banner: banner, model: model, press: press,
                               theme: theme(banner.drawn, banner.rightToLeft), space: space.size)
                        .id(banner.label + banner.lead)
                }
            }
            .frame(width: space.size.width, height: space.size.height)
        }
    }

    private func theme(_ drawn: Drawn, _ rtl: Bool) -> Theme {
        Theme(ground: drawn.config.ground, scheme: scheme, rtl: rtl, traits: model.traits)
    }
}

private struct HeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct FrameKey: PreferenceKey {
    static var defaultValue = CGRect.zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

private struct PlaceKey: PreferenceKey {
    static var defaultValue = CGRect.zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

/// The height of a row of choices that may be held, or nothing.
private struct FootKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct CardHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private extension EnvironmentValues {
    /// How much of the card is on the screen.
    var cardHeight: CGFloat {
        get { self[CardHeightKey.self] }
        set { self[CardHeightKey.self] = newValue }
    }
}

private let cardSpace = "consent-card"

/// The row of choices, with these margins around it. Where there is more card than screen it stays
/// at the card's foot while the words scroll behind it. Where it would take more than 60% of the
/// card, as at the largest text on a phone held sideways, it scrolls with them.
struct Held<Content: View>: View {
    let theme: Theme
    let top: CGFloat
    let bottom: CGFloat
    let content: Content

    @Environment(\.cardHeight) private var card
    /// The row's own place, wherever it is drawn.
    @State private var place = CGRect.zero

    init(theme: Theme, margin: [CGFloat], @ViewBuilder content: () -> Content) {
        self.theme = theme
        top = margin[0]
        bottom = margin[2]
        self.content = content()
    }

    private var move: CGFloat {
        guard card > 0, place.height <= card * 0.6 else { return 0 }
        return min(0, card - place.maxY)
    }

    var body: some View {
        // The air is the row's own, so that nothing moves where it need not stay.
        let air = Look.rowGap
        let held = move < -0.5
        content
            .padding(.vertical, air)
            .background(
                // While held it is solid, and takes the touches that land on it.
                ZStack {
                    theme.ground
                    VStack(spacing: 0) {
                        theme.edge.frame(height: 1)
                        Spacer(minLength: 0)
                        theme.edge.frame(height: 1)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {}
                .opacity(held ? 1 : 0)
                .allowsHitTesting(held)
                .accessibilityHidden(true))
            .offset(y: move)
            // Read after the offset, so this is the place in the layout and not where it is drawn.
            .background(GeometryReader { g in
                Color.clear.preference(key: PlaceKey.self, value: g.frame(in: .named(cardSpace)))
            })
            .onPreferenceChange(PlaceKey.self) { place = $0 }
            .padding(.top, top - air)
            .padding(.bottom, bottom - air)
            .zIndex(1)
            .preference(key: FootKey.self,
                        value: card > 0 && place.height <= card * 0.6 ? place.height : 0)
    }
}

/// The card, where the website puts it: at the foot, as wide as the website's where there is room,
/// the full width less its margins where there is not. It scrolls rather than leave the screen.
struct CardView<Content: View>: View {
    let model: ScreenModel
    let theme: Theme
    let space: CGSize
    let middle: Bool
    let choices: Bool
    /// Given the width inside the card's padding.
    let content: (CGFloat) -> Content

    @State private var height: CGFloat = 0
    @State private var foot: CGFloat = 0
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: ScreenModel, theme: Theme, space: CGSize, middle: Bool, choices: Bool,
         @ViewBuilder content: @escaping (CGFloat) -> Content) {
        self.model = model
        self.theme = theme
        self.space = space
        self.middle = middle
        self.choices = choices
        self.content = content
    }

    private var narrow: Bool { space.width <= Look.narrow }

    private var padding: EdgeInsets {
        let p = narrow ? Look.phonePadding : Look.cardPadding
        var top = p[0]
        var bottom = p[2]
        var sides = p[1]
        if choices {
            top = narrow ? Look.phoneChoicesPaddingTop : Look.choicesPaddingTop
        } else if narrow {
            top = Look.phoneFirstPadding
            bottom = Look.phoneFirstPadding
            sides = Look.phoneFirstPadding
        } else {
            top = Look.firstPaddingTop
            bottom = Look.firstPaddingBottom
        }
        return EdgeInsets(top: top, leading: sides, bottom: bottom, trailing: sides)
    }

    var body: some View {
        let width = max(0, narrow ? space.width - Look.phoneSides : Look.cardWidth)
        let limit = max(0, space.height - (narrow ? Look.phoneMaxHeight : Look.cardMaxHeight))
        let inset = padding
        let radius = RoundedRectangle(cornerRadius: Look.cardRadius, style: .circular)
        // Where the choices may cover words, the scroll view is told how much of its foot they
        // take, so that what a screen reader or a keyboard moves to is scrolled clear of them.
        // The words give up the same height, so the scroll is no longer for it.
        let covered = height > limit ? foot : 0
        ScrollView(.vertical) {
            content(max(0, width - inset.leading - inset.trailing))
                .padding(inset)
                .frame(width: width)
                .background(GeometryReader { g in
                    Color.clear.preference(key: HeightKey.self, value: g.size.height)
                })
                .padding(.bottom, -covered)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: covered)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onPreferenceChange(HeightKey.self) { height = $0 }
        .onPreferenceChange(FootKey.self) { foot = $0 }
        .environment(\.cardHeight, min(height, limit))
        .coordinateSpace(name: cardSpace)
        .frame(width: width, height: min(height, limit))
        .background(Glass(theme: theme, choices: choices, scrolls: height > limit))
        .clipShape(radius)
        // A shadow's radius is half the blur the website names.
        .shadow(color: .black.opacity(Double(Look.cardShadowOuter0[2])),
                radius: Look.cardShadowOuter0[1] / 2, x: 0, y: Look.cardShadowOuter0[0])
        .shadow(color: .black.opacity(Double(Look.cardShadowOuter1[2])),
                radius: Look.cardShadowOuter1[1] / 2, x: 0, y: Look.cardShadowOuter1[0])
        .background(GeometryReader { g in
            Color.clear.preference(key: FrameKey.self, value: g.frame(in: .global))
        })
        .onPreferenceChange(FrameKey.self) { model.cardFrame = $0 }
        .environment(\.layoutDirection, theme.rtl ? .rightToLeft : .leftToRight)
        .opacity(shown ? Double(Look.entranceTo) : Double(Look.entranceFrom))
        .onAppear {
            let ease = Look.entranceEasing
            withAnimation(reduceMotion ? nil : .timingCurve(
                ease[0], ease[1], ease[2], ease[3], duration: Double(Look.entranceTime))) {
                shown = true
            }
        }
        .padding(.bottom, middle ? 0 : (narrow ? Look.phoneBottom : Look.cardBottom))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: middle ? .center : .bottom)
    }
}

private struct Blur: UIViewRepresentable {
    let dark: Bool

    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: effect)
    }

    func updateUIView(_ view: UIVisualEffectView, context: Context) {
        view.effect = effect
    }

    private var effect: UIBlurEffect {
        UIBlurEffect(style: dark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight)
    }
}

/// The system's thinnest material behind the tint, the light across its top, its rims and its edge.
/// With Reduce Transparency the ground is solid. So it is on a card that scrolls, where the ground of
/// the held choices is solid: the two are then one colour.
private struct Glass: View {
    let theme: Theme
    let choices: Bool
    let scrolls: Bool
    @Environment(\.accessibilityReduceTransparency) private var solid

    init(theme: Theme, choices: Bool, scrolls: Bool) {
        self.theme = theme
        self.choices = choices
        self.scrolls = scrolls
    }

    private var tint: Double {
        if choices { return Double(theme.dark ? Look.choicesTintDark : Look.choicesTintLight) }
        return Double(theme.dark ? Look.tintDark : Look.tintLight)
    }

    var body: some View {
        let radius = Look.cardRadius
        ZStack {
            if solid || scrolls {
                theme.ground.opacity(Double(Look.opaqueGroundAlpha))
            } else {
                Blur(dark: theme.dark)
                theme.ground.opacity(tint)
            }
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .white.opacity(theme.sheen), location: 0),
                    .init(color: .white.opacity(0), location: Look.sheenEnd),
                ]),
                startPoint: .top, endPoint: .bottom)
            RoundedRectangle(cornerRadius: radius - 1, style: .circular)
                .strokeBorder(theme.low, lineWidth: 1)
                .padding(1)
            RoundedRectangle(cornerRadius: radius - 1, style: .circular)
                .strokeBorder(theme.rim, lineWidth: 1)
                .padding(1)
                .mask(VStack(spacing: 0) {
                    Rectangle().frame(height: radius)
                    Spacer(minLength: 0)
                })
            RoundedRectangle(cornerRadius: radius, style: .circular)
                .strokeBorder(theme.edge, lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif
