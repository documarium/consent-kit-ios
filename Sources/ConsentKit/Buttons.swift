#if canImport(UIKit)
import SwiftUI
import UIKit

/// California's privacy choices icon, drawn from the parity file's shape. The paths are written out
/// below as points; a test on the simulator fails when the file's paths are not these.
struct CaliforniaIcon: View {
    static let blue = "M7 0.75h10.5L13.5 13.25H7A6.25 6.25 0 0 1 7 0.75z"
    static let tick = "M5.2 7.1l1.9 1.9 3.4-3.7"
    static let cross = "M19.6 4.8l4.4 4.4M24 4.8l-4.4 4.4"

    var body: some View {
        Canvas { context, size in
            var c = context
            c.scaleBy(x: size.width / Look.iconWidth, y: size.height / Look.iconHeight)
            let paper = Color(uiColor: UIColor(argb: Look.iconPaper))
            let blue = Color(uiColor: UIColor(argb: Look.iconBlue))
            let pill = Path(roundedRect: CGRect(x: Look.iconRectX, y: Look.iconRectY,
                                                width: Look.iconRectWidth,
                                                height: Look.iconRectHeight),
                            cornerRadius: Look.iconRectRx)
            c.fill(pill, with: .color(paper))
            c.stroke(pill, with: .color(blue), lineWidth: Look.iconRectStrokeWidth)

            var half = Path()
            half.move(to: CGPoint(x: 7, y: 0.75))
            half.addLine(to: CGPoint(x: 17.5, y: 0.75))
            half.addLine(to: CGPoint(x: 13.5, y: 13.25))
            half.addLine(to: CGPoint(x: 7, y: 13.25))
            // In a view's coordinates `clockwise: false` runs from the bottom round the left.
            half.addArc(center: CGPoint(x: 7, y: 7), radius: 6.25, startAngle: .degrees(90),
                        endAngle: .degrees(270), clockwise: false)
            half.closeSubpath()
            c.fill(half, with: .color(blue))

            let line = StrokeStyle(lineWidth: Look.iconRectStrokeWidth, lineCap: .round,
                                   lineJoin: .round)
            var tick = Path()
            tick.move(to: CGPoint(x: 5.2, y: 7.1))
            tick.addLine(to: CGPoint(x: 7.1, y: 9))
            tick.addLine(to: CGPoint(x: 10.5, y: 5.3))
            c.stroke(tick, with: .color(paper), style: line)
            var cross = Path()
            cross.move(to: CGPoint(x: 19.6, y: 4.8))
            cross.addLine(to: CGPoint(x: 24, y: 9.2))
            cross.move(to: CGPoint(x: 24, y: 4.8))
            cross.addLine(to: CGPoint(x: 19.6, y: 9.2))
            c.stroke(cross, with: .color(blue), style: line)
        }
        .frame(width: Look.iconWidth, height: Look.iconHeight)
        .accessibilityHidden(true)
    }
}

/// One choice: every button of a row is the same size and weight.
struct Choice: Identifiable {
    let id: String
    let label: String
    var icon = false
    let press: () -> Void
}

/// A row of choices: side by side while every label fits one line, else stacked at one height in the
/// order written. Three first try the first across the top with the other two below.
struct ButtonRow: View {
    let choices: [Choice]
    let width: CGFloat
    let theme: Theme

    private var font: UIFont { theme.font(1, semibold: true) }
    private var sides: CGFloat { Look.buttonPadding[1] + Look.buttonPadding[3] }

    private func extra(_ c: Choice) -> CGFloat {
        sides + (c.icon ? Look.iconWidth + Look.iconGap : 0)
    }

    private func cell(_ columns: Int) -> CGFloat {
        let n = CGFloat(max(1, columns))
        return max(0, (width - Look.rowGap * (n - 1)) / n).rounded(.down)
    }

    private func fits(_ columns: Int) -> Bool {
        // In two columns the first of three has a line to itself, as on the website.
        let firstAlone = columns == 2 && choices.count == 3
        return choices.enumerated().allSatisfy { i, c in
            (c.label as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
                <= cell(firstAlone && i == 0 ? 1 : columns) - extra(c)
        }
    }

    /// The buttons of each line.
    private var lines: [[Choice]] {
        let n = choices.count
        if n <= 1 || fits(n) { return [choices] }
        if n == 3 && fits(2) { return [[choices[0]], Array(choices.dropFirst())] }
        return choices.map { [$0] }
    }

    private func height(_ lines: [[Choice]]) -> CGFloat {
        var tallest = max(Look.buttonHeight, Look.minTap)
        for line in lines {
            for c in line {
                let box = (c.label as NSString).boundingRect(
                    with: CGSize(width: max(1, cell(line.count) - extra(c)),
                                 height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: [.font: font], context: nil)
                tallest = max(tallest, box.height.rounded(.up)
                    + Look.buttonPadding[0] + Look.buttonPadding[2])
            }
        }
        return tallest
    }

    var body: some View {
        let lines = self.lines
        let height = self.height(lines)
        VStack(spacing: Look.rowGap) {
            ForEach(lines.indices, id: \.self) { i in
                HStack(spacing: Look.rowGap) {
                    ForEach(lines[i]) { c in
                        ChoiceButton(choice: c, theme: theme, width: cell(lines[i].count),
                                     height: height)
                    }
                }
            }
        }
        .frame(width: width)
    }
}

struct ChoiceButton: View {
    let choice: Choice
    let theme: Theme
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Look.buttonRadius, style: .circular)
        Button(action: choice.press) {
            HStack(spacing: Look.iconGap) {
                if choice.icon { CaliforniaIcon() }
                Text(choice.label)
                    .font(Font(theme.font(1, semibold: true)))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundColor(theme.text)
            .frame(width: width, height: height)
            .background(shape.fill(theme.buttonFill))
            .overlay(shape.strokeBorder(theme.ink.opacity(theme.ring),
                                        lineWidth: Look.buttonOutlineWidth))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(choice.id)
    }
}

/// Our switch: 50 by 30 points, drawn from the parity file.
struct SwitchDrawing: View {
    let on: Bool
    let theme: Theme

    var body: some View {
        let track = RoundedRectangle(cornerRadius: Look.switchRadius, style: .circular)
        ZStack(alignment: .leading) {
            if on {
                track.fill(theme.text)
            } else {
                track.strokeBorder(theme.ink.opacity(Double(Look.switchOutlineAlpha)),
                                   lineWidth: Look.switchOutlineWidth)
            }
            Circle()
                .fill(on ? theme.invert.opacity(Double(Look.knobOnOpacity))
                    : theme.text.opacity(Double(Look.knobOffOpacity)))
                .frame(width: Look.knobSize, height: Look.knobSize)
                .padding(.leading, on ? Look.knobOn : Look.knobInset)
        }
        .frame(width: Look.switchWidth, height: Look.switchHeight)
    }
}

/// A purpose's name and its switch, one thing to touch and to hear.
struct KitToggle: ToggleStyle {
    let theme: Theme

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: Look.labelGap) {
                configuration.label
                Spacer(minLength: 0)
                SwitchDrawing(on: configuration.isOn, theme: theme)
            }
            .frame(minHeight: max(Look.labelHeight, Look.minTap))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
