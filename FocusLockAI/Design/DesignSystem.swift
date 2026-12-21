import SwiftUI
import AppKit

enum FL {
    // Each colour is (light, dark) and follows the system appearance. The locked
    // workspace forces dark with preferredColorScheme, so it resolves to the dark values.
    static let canvas = Color(light: 0xF5F5F7, dark: 0x0D0E11)
    static let surface = Color(light: 0xFFFFFF, dark: 0x14161B)
    static let elevated = Color(light: 0xECECF1, dark: 0x1C1F26)
    static let accent = Color(light: 0x4F46E5, dark: 0x6366F1)

    static let accentLight = Color(light: 0x4338CA, dark: 0xA5B4FC)
    static let primaryText = Color(light: 0x18181B, dark: 0xF4F4F5)
    static let secondaryText = Color(light: 0x52525B, dark: 0xA1A1AA)
    static let muted = Color(light: 0x666672, dark: 0x71717A)

    static let success = Color(light: 0x047857, dark: 0x34D399)
    static let warning = Color(light: 0xB45309, dark: 0xFBBF24)
    static let danger = Color(light: 0xBE123C, dark: 0xFB7185)

    static let border = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.08)
            : NSColor.black.withAlphaComponent(0.10)
    })

    static let spring = Animation.spring(
        response: 0.3,
        dampingFraction: 0.8
    )
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }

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
                LinearGradient(
                    colors: [
                        FL.accent,
                        Color(hex: 0x5558DD)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(
                RoundedRectangle(
                    cornerRadius: 11,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11)
                    .stroke(Color.white.opacity(0.12))
            )
            .shadow(
                color: FL.accent.opacity(0.18),
                radius: 14,
                y: 5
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
