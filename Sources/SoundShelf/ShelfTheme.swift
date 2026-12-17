import AppKit
import SwiftUI

enum ShelfTheme: String, CaseIterable, Identifiable {
    case system
    case blackGlass
    case glacier
    case ember
    case aurora
    case porcelain
    case seaGlass
    case roseQuartz
    case deepOcean

    static let preferenceKey = "shelfTheme"

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "System"
        case .blackGlass: "Black Glass"
        case .glacier: "Glacier"
        case .ember: "Ember"
        case .aurora: "Aurora"
        case .porcelain: "Porcelain"
        case .seaGlass: "Sea Glass"
        case .roseQuartz: "Rose Quartz"
        case .deepOcean: "Deep Ocean"
        }
    }

    var description: String {
        switch self {
        case .system: "Follows macOS"
        case .blackGlass: "Smoked charcoal"
        case .glacier: "Ice-blue frost"
        case .ember: "Smoked copper"
        case .aurora: "Violet and teal"
        case .porcelain: "Warm ivory"
        case .seaGlass: "Frosted mint"
        case .roseQuartz: "Soft rose"
        case .deepOcean: "Atlantic blue"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .blackGlass, .ember, .aurora, .deepOcean: .dark
        case .glacier, .porcelain, .seaGlass, .roseQuartz: .light
        }
    }

    var appearance: NSAppearance? {
        guard let colorScheme else { return nil }
        return NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
    }
}

struct ShelfPalette {
    let theme: ShelfTheme
    let dark: Bool

    func panelOpacity(_ preference: Double?) -> Double {
        guard let preference, (0...1).contains(preference) else { return colors.opacity }
        return preference
    }

    func surface(opaque: Bool, opacity preference: Double? = nil) -> LinearGradient {
        let colors = colors
        let opacity = opaque ? 1 : panelOpacity(preference)
        let base = color(colors.base).opacity(opacity)
        let highlight = opaque ? base : color(colors.highlight).opacity(opacity)
        return LinearGradient(colors: [highlight, base], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var activeBackground: Color { text.opacity(dark ? 0.085 : 0.055) }
    var buttonBackground: Color { text.opacity(0.10) }
    var greenBackground: Color { green.opacity(0.16) }
    var glassTint: Color? { colors.glassTint.map { color($0).opacity(0.24) } }
    var text: Color { color(colors.text) }
    var secondary: Color { color(colors.secondary) }
    var accent: Color { color(colors.accent) }
    var green: Color { adaptive(0x187B37, 0x7AE39A) }
    var red: Color { adaptive(0xC32E36, 0xFF9296) }

    private struct Colors {
        let highlight: UInt32
        let base: UInt32
        let opacity: Double
        let text: UInt32
        let secondary: UInt32
        let accent: UInt32
        var glassTint: UInt32? = nil
    }

    private var colors: Colors {
        switch theme {
        case .system, .blackGlass:
            if dark {
                return Colors(highlight: 0x292B31, base: 0x111114, opacity: 0.70,
                              text: 0xF5F5F7, secondary: 0xB8B8C0, accent: 0x80BDFF)
            }
            return Colors(highlight: 0xFFFFFF, base: 0xF7F7F8, opacity: 0.48,
                          text: 0x1C1C1E, secondary: 0x56565D, accent: 0x0964CE)
        case .glacier:
            return Colors(highlight: 0xF0FCFF, base: 0xC6DFF3, opacity: 0.79,
                          text: 0x122A41, secondary: 0x3D5469, accent: 0x17588E, glassTint: 0x75B7EA)
        case .porcelain:
            return Colors(highlight: 0xFFFBEC, base: 0xE8D9BC, opacity: 0.82,
                          text: 0x322A20, secondary: 0x594A35, accent: 0x794D25, glassTint: 0xDBB579)
        case .seaGlass:
            return Colors(highlight: 0xEDFCF5, base: 0xBFE2D3, opacity: 0.81,
                          text: 0x16332E, secondary: 0x38564E, accent: 0x155D4F, glassTint: 0x65BC9E)
        case .roseQuartz:
            return Colors(highlight: 0xFFF2F6, base: 0xEBC8D7, opacity: 0.81,
                          text: 0x402333, secondary: 0x654352, accent: 0x8C385A, glassTint: 0xDF8BAB)
        case .ember:
            return Colors(highlight: 0x593327, base: 0x221514, opacity: 0.87,
                          text: 0xFFF1E7, secondary: 0xE6C6B2, accent: 0xFFC18D, glassTint: 0xEA9A69)
        case .aurora:
            return Colors(highlight: 0x3F3268, base: 0x142B3B, opacity: 0.87,
                          text: 0xF4F2FF, secondary: 0xD0C9E8, accent: 0xA4E5DE, glassTint: 0x9A8DE9)
        case .deepOcean:
            return Colors(highlight: 0x183D6A, base: 0x101C39, opacity: 0.86,
                          text: 0xEEF7FF, secondary: 0xB8CDE9, accent: 0x8DC5FF, glassTint: 0x4D96E5)
        }
    }

    private func adaptive(_ light: UInt32, _ darkValue: UInt32) -> Color {
        color(dark ? darkValue : light)
    }

    private func color(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double((value >> 16) & 255) / 255,
              green: Double((value >> 8) & 255) / 255,
              blue: Double(value & 255) / 255, opacity: 1)
    }
}

struct ShelfThemePicker: View {
    @Binding var selection: ShelfTheme
    @Binding var opacity: Double?
    @Binding var glassTransparency: Double
    let palette: ShelfPalette
    let done: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var solidSurface: Bool { reduceTransparency || contrast == .increased }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Appearance")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                systemThemeButton
                Button("Done", action: done)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            themeGroup("Light", scheme: .light)
            themeGroup("Dark", scheme: .dark)
            Divider()
                .accessibilityHidden(true)
            opacityControls
        }
        .padding(16)
        .frame(width: 560)
        .foregroundStyle(palette.text)
    }

    private func themeGroup(_ title: String, scheme: ColorScheme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                ForEach(ShelfTheme.allCases.filter { $0.colorScheme == scheme }) { theme in
                    themeButton(theme)
                }
            }
        }
    }

    private var opacityControls: some View {
        let tint = Binding(
            get: { solidSurface ? 1 : palette.panelOpacity(opacity) },
            set: { opacity = ($0 * 100).rounded() / 100 }
        )
        let transparency = Binding(
            get: { solidSurface ? 0 : ShelfBackdrop.normalizedTransparency(glassTransparency) },
            set: { glassTransparency = ($0 * 100).rounded() / 100 }
        )
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 20) {
                percentageControl("Panel Opacity", level: tint, canReset: opacity != nil) {
                    opacity = nil
                }
                percentageControl("Glass Transparency", level: transparency, canReset: glassTransparency != 0) {
                    glassTransparency = 0
                }
            }
            if solidSurface {
                Text("A macOS accessibility setting is using a solid panel.")
                    .font(.caption)
                    .foregroundStyle(palette.secondary)
            }
        }
    }

    private func percentageControl(
        _ title: String, level: Binding<Double>, canReset: Bool, reset: @escaping () -> Void
    ) -> some View {
        let percentage = level.wrappedValue.formatted(.percent.precision(.fractionLength(0)))
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
                Spacer()
                Text(percentage)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(palette.secondary)
                    .accessibilityHidden(true)
                Button("Reset", action: reset)
                    .controlSize(.small)
                    .accessibilityLabel("Reset \(title.lowercased())")
                    .disabled(!canReset)
            }
            Slider(value: level, in: 0...1) {
                Text(title)
            }
            .labelsHidden()
            .tint(palette.accent)
            .accessibilityValue(percentage)
        }
        .disabled(solidSurface)
    }

    private var systemThemeButton: some View {
        let selected = selection == .system
        return Button {
            selection = .system
        } label: {
            Label("System", systemImage: selected ? "checkmark" : "circle.lefthalf.filled")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help(ShelfTheme.system.description)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func themeButton(_ theme: ShelfTheme) -> some View {
        let selected = selection == theme
        let shape = RoundedRectangle(cornerRadius: 12)
        return Button {
            selection = theme
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                preview(theme)
                HStack(spacing: 4) {
                    Text(theme.title)
                        .font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(palette.accent)
                    }
                }
                Text(theme.description)
                    .font(.caption)
                    .foregroundStyle(palette.secondary)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.text.opacity(selected ? 0.10 : 0.045), in: shape)
            .overlay {
                shape.strokeBorder(selected ? palette.accent : palette.text.opacity(contrast == .increased ? 0.40 : 0.14))
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(theme.title)
        .accessibilityHint(theme.description)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func preview(_ theme: ShelfTheme) -> some View {
        let sample = ShelfPalette(theme: theme, dark: theme.colorScheme == .dark)
        let shape = RoundedRectangle(cornerRadius: 7)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Image(systemName: "waveform")
                    .font(.system(size: 11, weight: .semibold))
                Capsule()
                    .fill(sample.text.opacity(0.24))
                    .frame(height: 3)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(sample.accent)
                            .frame(width: 22)
                    }
            }
            Image(systemName: "play.fill")
                .font(.system(size: 8, weight: .semibold))
                .frame(width: 24, height: 24)
                .background(sample.accent.opacity(0.15), in: Circle())
        }
        .foregroundStyle(sample.accent)
        .padding(.horizontal, 10)
        .frame(height: 43)
        .background(sample.surface(opaque: false, opacity: 1), in: shape)
        .overlay { shape.strokeBorder(.white.opacity(sample.dark ? 0.22 : 0.65)) }
        .accessibilityHidden(true)
    }
}
