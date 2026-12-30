import SwiftUI

/// The look of the windows: dark and calm like the pop-up, and orange only where it matters.
enum Look {
    static let back = Color(red: 0.105, green: 0.1, blue: 0.1), card = Color.white.opacity(0.055), line = Color.white.opacity(0.09)
    static let good = Color(red: 0.36, green: 0.75, blue: 0.47)
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(RoundedRectangle(cornerRadius: 10).fill(Look.card)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Look.line))
    }
}

struct Line: View { var body: some View { Rectangle().fill(Look.line).frame(height: 1).padding(.leading, 14) } }

/// What a switch or a slider is for, so that it can be called by its name with Voice Control.
private struct RowTitle: EnvironmentKey { static let defaultValue = "" }
extension EnvironmentValues { var rowTitle: String { get { self[RowTitle.self] } set { self[RowTitle.self] = newValue } } }

struct Row<Control: View>: View {
    let title: Phrase
    var detail: Phrase = ""
    @ViewBuilder let control: Control
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title.text).font(.system(size: 13.5, weight: .medium)).foregroundStyle(.white.opacity(0.95))
                if !detail.isEmpty { Text(detail.text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.52)).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
            control.environment(\.rowTitle, title.text)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .accessibilityElement(children: .contain).accessibilityLabel(title.text)
    }
}

struct Push: View {
    let title: Phrase
    var kind = Kind.plain
    var isOn = true, isSmall = false
    let action: () -> Void
    enum Kind { case plain, main, danger }
    @State private var isHovered = false
    var body: some View {
        Button(action: action) {
            Text(title.text).font(.system(size: isSmall ? 12 : 13, weight: .semibold)).fixedSize()
                .foregroundStyle(kind == .danger ? Color(red: 1, green: 0.58, blue: 0.54) : .white.opacity(0.95))
                .padding(.horizontal, isSmall ? 11 : 14).padding(.vertical, isSmall ? 6 : 7)
                .background(Capsule().fill(kind == .main ? orange.opacity(isHovered ? 1 : 0.92) : .white.opacity(isHovered ? 0.2 : 0.12))).contentShape(Capsule())
        }
        .buttonStyle(.plain).disabled(!isOn).opacity(isOn ? 1 : 0.4).onHover { isHovered = $0 }
    }
}

struct Flip: View {
    @Environment(\.rowTitle) private var title
    let isOn: Bool
    let turn: () -> Void
    var body: some View {
        Button(action: turn) {
            Capsule().fill(isOn ? orange : .white.opacity(0.28)).frame(width: 38, height: 22)
                .overlay(alignment: isOn ? .trailing : .leading) { Circle().fill(.white).padding(2) }
                .animation(.spring(duration: 0.2), value: isOn)
        }
        .buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(shown(isOn ? "on" : "off")).accessibilityAddTraits(.isToggle)
    }
}

struct Choice: View {
    let options: [(value: String, title: String)]
    let value: String
    let choose: (String) -> Void
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                Button { choose(option.value) } label: {
                    Text(option.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(option.value == value ? 1 : 0.6))
                        .padding(.horizontal, 11).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(option.value == value ? 0.2 : 0.001)))
                }
                .buttonStyle(.plain).accessibilityAddTraits(option.value == value ? .isSelected : [])
            }
        }
        .padding(2).background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.07))).fixedSize()
    }
}

/// One of a few, as a row with a round mark.
struct Mark: View {
    let title: Phrase, detail: Phrase, isOn: Bool
    let choose: () -> Void
    var body: some View {
        Button(action: choose) {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "largecircle.fill.circle" : "circle").font(.system(size: 17)).foregroundStyle(isOn ? orange : .white.opacity(0.35))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.text).font(.system(size: 13.5, weight: .medium)).foregroundStyle(.white.opacity(0.95))
                    Text(detail.text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.52))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 9).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct Picker: View {
    @Environment(\.rowTitle) private var row
    let options: [(value: String, title: String)]
    let value: String
    let choose: (String) -> Void
    var body: some View {
        Menu {
            ForEach(options, id: \.value) { option in
                Button { choose(option.value) } label: { if option.value == value { Label(option.title, systemImage: "checkmark") } else { Text(option.title) } }
            }
        } label: {
            HStack(spacing: 7) {
                Text(options.first { $0.value == value }?.title ?? value).lineLimit(1).truncationMode(.middle).frame(maxWidth: 170).fixedSize(horizontal: true, vertical: false)
                Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true).font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.55))
            }
            .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 11).padding(.vertical, 6).background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.1)))
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(row).accessibilityValue(options.first { $0.value == value }?.title ?? value)
    }
}

/// level: a line behind the dot, such as a voice that has to pass it.
struct Slide: View {
    @Environment(\.rowTitle) private var title
    let value: Double
    var level: Double?
    var width = 150.0
    let move: (Double) -> Void
    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.white.opacity(0.14)).frame(width: width, height: 5)
            Capsule().fill(level == nil ? orange : Look.good).frame(width: width * min(1, max(0, level ?? value)), height: 5)
            Circle().fill(.white).frame(width: 17, height: 17).shadow(radius: 2).offset(x: (width - 17) * value)
        }
        .frame(width: width, height: 24).contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { move(min(1, max(0, ($0.location.x - 8.5) / (width - 17)))) })
        .focusable().onMoveCommand { if $0 == .left || $0 == .right { move(min(1, max(0, value + ($0 == .right ? 0.05 : -0.05)))) } }
        .accessibilityElement().accessibilityLabel(title).accessibilityValue(shown("\(Int(value * 100)) percent"))
        .accessibilityAdjustableAction { move(min(1, max(0, value + ($0 == .increment ? 0.1 : -0.1)))) }
    }
}

struct Meter: View {
    let level: Double
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<14, id: \.self) { RoundedRectangle(cornerRadius: 1.5).fill(Double($0) < level * 14 ? orange : .white.opacity(0.14)).frame(width: 4, height: 13) }
        }
        .accessibilityHidden(true)
    }
}

/// Click it, and press the new shortcut. Delete turns it off, a click somewhere else changes nothing.
struct KeyField: View {
    @Environment(\.rowTitle) private var row
    let label: String?
    let isWaiting: Bool
    let click: () -> Void
    var body: some View {
        Button(action: click) {
            Text(words).font(.system(size: 13, weight: .semibold)).foregroundStyle(isWaiting ? orange : .white.opacity(label == nil ? 0.5 : 0.95))
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(isWaiting ? 0.001 : 0.1)))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(isWaiting ? orange : .white.opacity(0.18), lineWidth: isWaiting ? 1.5 : 1)).fixedSize()
        }
        .buttonStyle(.plain).accessibilityLabel(row).accessibilityValue(words)
    }
    private var words: String { isWaiting ? shown("Press a key") : label ?? shown("Off") }
}
