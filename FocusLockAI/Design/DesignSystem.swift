import SwiftUI
import AppKit

enum FL {
    static let canvas = dynamic(light: 0xF6F6F4, dark: 0x0D0E11)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x14161B)
    static let elevated = dynamic(light: 0xECECEA, dark: 0x1C1F26)
    static let accent = Color(hex: 0x4F52E5)

    static let accentLight = dynamic(light: 0x3F42C4, dark: 0xA5B4FC)
    static let primaryText = dynamic(light: 0x18181B, dark: 0xF4F4F5)
    static let secondaryText = dynamic(light: 0x4B4B53, dark: 0xB4B4BD)
    static let muted = dynamic(light: 0x64646C, dark: 0x8E8E98)

    static let success = dynamic(light: 0x047857, dark: 0x34D399)
    static let warning = dynamic(light: 0x92540B, dark: 0xFBBF24)
    static let danger = dynamic(light: 0xBE123C, dark: 0xFB7185)

    static let border = Color.primary.opacity(0.1)

    /// nil (no animation) when Reduce Motion is on.
    static var spring: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? nil
            : .spring(response: 0.3, dampingFraction: 0.8)
    }

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(Color(hex: isDark ? dark : light))
        })
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

struct SurfaceModifier: ViewModifier {
    var radius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(
                    cornerRadius: radius,
                    style: .continuous
                )
                .fill(FL.surface)
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: radius,
                    style: .continuous
                )
                .stroke(FL.border, lineWidth: 1)
            )
    }
}

extension View {
    func flSurface(radius: CGFloat = 14) -> some View {
        modifier(SurfaceModifier(radius: radius))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                FL.accent,
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(
                FL.spring,
                value: configuration.isPressed
            )
    }
}

struct IconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(FL.secondaryText)
            .frame(width: 32, height: 32)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(
                        configuration.isPressed
                            ? FL.elevated
                            : Color.clear
                    )
            )
    }
}

struct SectionCaption: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(1.3)
            .foregroundStyle(FL.muted)
    }
}

struct FocusLogo: View {
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "scope")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(FL.accentLight)

            Text("FocusLock")
                .font(.system(size: 17, weight: .semibold))

            Text("AI")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(FL.accentLight)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    FL.accent.opacity(0.14),
                    in: Capsule()
                )
        }
    }
}
