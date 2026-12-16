import SwiftUI

enum Theme {
    static let ink = Color(red: 0.025, green: 0.045, blue: 0.065)
    static let deep = Color(red: 0.045, green: 0.095, blue: 0.12)
    static let bone = Color(red: 0.94, green: 0.95, blue: 0.91)
    static let mint = Color(red: 0.50, green: 0.95, blue: 0.78)
    static let muted = bone.opacity(0.64)
    static let line = bone.opacity(0.12)

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold).width(.expanded) }
}

extension Category {
    var color: Color {
        switch self {
        case .caches: Theme.mint
        case .logs: Color(red: 1.0, green: 0.72, blue: 0.45)
        case .xcode: Color(red: 0.45, green: 0.76, blue: 1.0)
        case .devCaches: Color(red: 0.80, green: 0.93, blue: 0.42)
        case .downloads: Color(red: 1.0, green: 0.52, blue: 0.45)
        case .largeFiles: Color(red: 1.0, green: 0.86, blue: 0.40)
        case .trash: Color(red: 0.72, green: 0.76, blue: 0.82)
        }
    }
}

/// Slow light drifting behind everything.
struct Backdrop: View {
    let tint: Color
    @State private var drift = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.deep, Theme.ink], startPoint: .topTrailing, endPoint: .bottomLeading)
            Ellipse().fill(tint.opacity(0.13)).frame(width: 620, height: 380).blur(radius: 120)
                .offset(x: drift ? 330 : 190, y: drift ? -190 : -90)
        }
        .animation(.smooth(duration: 1.2), value: tint)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { drift = true }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Main action. A band of light crosses it on hover.
struct PrimaryButton: ButtonStyle {
    var tint: Color = Theme.mint
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .padding(.horizontal, 24).frame(height: 46)
            .background {
                Capsule().fill(tint)
                    .overlay {
                        GeometryReader { g in
                            LinearGradient(colors: [.clear, .white.opacity(0.65), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 60)
                                .rotationEffect(.degrees(18))
                                .offset(x: hover ? g.size.width + 40 : -100)
                        }
                    }
                    .clipShape(Capsule())
                    .shadow(color: tint.opacity(hover ? 0.45 : 0.2), radius: hover ? 24 : 12, y: 4)
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(enabled ? 1 : 0.35)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
            .onHover { h in withAnimation(h ? .easeOut(duration: 0.55) : .linear(duration: 0)) { hover = h && enabled } }
    }
}

struct QuietButton: ButtonStyle {
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.bone)
            .lineLimit(1)
            .padding(.horizontal, 18).frame(height: 46)
            .background(Capsule().fill(Theme.bone.opacity(configuration.isPressed ? 0.18 : hover ? 0.13 : 0.07)))
            .contentShape(Capsule())
            .onHover { h in withAnimation(.snappy(duration: 0.2)) { hover = h } }
    }
}
