import SwiftUI
import UIKit

// MARK: - Haptics

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

// MARK: - Bounce tap

/// Springy press: scales to 0.92 and springs back. Respects Reduce Motion.
struct BounceStyle: ButtonStyle {
    var scale: CGFloat = 0.92
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == BounceStyle {
    static var bounce: BounceStyle { BounceStyle() }
}

// MARK: - Appear (fade + rise)

struct RiseIn: ViewModifier {
    var delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .scaleEffect(shown || reduceMotion ? 1 : 0.98)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.85).delay(delay)) {
                    shown = true
                }
            }
    }
}

extension View {
    func riseIn(_ delay: Double = 0) -> some View { modifier(RiseIn(delay: delay)) }
}

// MARK: - Aurora background

struct AuroraBackground: View {
    @Environment(\.palette) private var p

    var body: some View {
        p.background.ignoresSafeArea()
    }
}

// MARK: - Cards

/// Borderless card: #121017, 24pt corners, 20pt padding.
struct FlatCard<Content: View>: View {
    @Environment(\.palette) private var p
    var padding: CGFloat = Space.card
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.card, in: .rect(cornerRadius: Radius.card, style: .continuous))
    }
}

/// Kept for existing screens; now identical to the clean borderless card.
struct GlassCard<Content: View>: View {
    var padding: CGFloat = Space.card
    @ViewBuilder var content: Content

    var body: some View {
        FlatCard(padding: padding) { content }
    }
}

// MARK: - Buttons

struct PrimaryButton: View {
    @Environment(\.palette) private var p
    let title: String
    var icon: String? = nil
    var isLoading = false
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView().tint(.white)
                } else if let icon {
                    Image(systemName: icon).font(.system(size: 16, weight: .bold))
                }
                Text(title).font(.sora(16, .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(p.primary, in: .capsule)
            .opacity(disabled ? 0.45 : 1)
        }
        .buttonStyle(.bounce)
        .disabled(disabled || isLoading)
    }
}

struct SecondaryButton: View {
    @Environment(\.palette) private var p
    let title: String
    var icon: String? = nil
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 15, weight: .semibold)) }
                Text(title).font(.sora(15, .semibold))
            }
            .foregroundStyle(p.text)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .contentShape(.capsule)
            .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
        }
        .buttonStyle(.bounce)
    }
}

struct Chip: View {
    @Environment(\.palette) private var p
    let title: String
    var icon: String? = nil
    var selected = false
    var compact = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 13, weight: .semibold)) }
                Text(title)
                    .font(.outfit(compact ? 13 : 14, .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, compact ? 9 : 14)
            .frame(height: compact ? 38 : 36)
            .foregroundStyle(selected ? p.pillSelectedText : p.text)
            .background {
                if selected { Capsule().fill(p.pillSelected) } else { Capsule().fill(p.card) }
            }
        }
        .buttonStyle(.bounce)
    }
}

// MARK: - Ring

struct ProgressRing<Center: View>: View {
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: Double
    var lineWidth: CGFloat = 16
    var color: Color? = nil
    var glows = true
    @ViewBuilder var center: Center
    @State private var drawn: Double = 0

    var body: some View {
        ZStack {
            Circle().stroke(p.text.opacity(0.07), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(drawn, 1)))
                .stroke(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(AngularGradient(colors: [p.primary, p.glow, p.primary], center: .center)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: (color ?? p.glow).opacity(glows ? p.glowOpacity * 0.5 : 0), radius: 8)
            center
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 1.1, dampingFraction: 0.9)) { drawn = progress }
        }
        .onChange(of: progress) { _, new in
            withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.85)) { drawn = new }
        }
    }
}

// MARK: - Macro bar

struct MacroBar: View {
    @Environment(\.palette) private var p
    let label: String
    let eaten: Double
    let goal: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.outfit(13, .medium)).foregroundStyle(p.muted)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15))
                    Capsule().fill(color)
                        .frame(width: geo.size.width * min(1, goal > 0 ? eaten / goal : 0))
                        .animation(.spring(response: 0.7, dampingFraction: 0.85), value: eaten)
                }
            }
            .frame(height: 8)
            HStack(spacing: 2) {
                Text("\(Int(eaten.rounded()))").font(.sora(15, .bold)).foregroundStyle(p.text).monospacedDigit()
                Text("/ \(Int(goal.rounded()))g").font(.outfit(13)).foregroundStyle(p.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Labels

struct SectionTitle: View {
    @Environment(\.palette) private var p
    let title: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title).font(.sora(18, .bold)).foregroundStyle(p.text)
            Spacer()
            if let trailing, let action {
                Button(trailing, action: action)
                    .font(.outfit(14, .semibold))
                    .foregroundStyle(p.accentText)
                    .buttonStyle(.bounce)
            }
        }
    }
}

/// "AI-generated · may be inaccurate" + Report.
struct AILabel: View {
    @Environment(\.palette) private var p
    @State private var reported = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles").font(.system(size: 10, weight: .bold))
            Text("AI-generated · may be inaccurate").font(.outfit(11, .medium))
            Spacer(minLength: 4)
            Button(reported ? "Reported" : "Report") {
                Haptics.tap()
                reported = true
            }
            .font(.outfit(11, .semibold))
            .disabled(reported)
        }
        .foregroundStyle(p.muted)
    }
}

/// Small emoji+title header used on full-screen pages.
struct ScreenHeader: View {
    @Environment(\.palette) private var p
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.sora(30, .heavy)).foregroundStyle(p.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .allowsTightening(true)
            if let subtitle {
                Text(subtitle).font(.outfit(15)).foregroundStyle(p.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Omni logo: glowing circular "O".
struct OmniLogo: View {
    @Environment(\.palette) private var p
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            Circle()
                .stroke(p.gradient, lineWidth: size * 0.16)
                .shadow(color: p.glow.opacity(0.9), radius: size * 0.18)
                .shadow(color: p.primary.opacity(0.6), radius: size * 0.4)
            Circle()
                .fill(p.glow.opacity(0.18))
                .padding(size * 0.2)
                .blur(radius: size * 0.08)
        }
        .frame(width: size, height: size)
    }
}

/// Day/Night switch with an animated flip icon.
struct ThemeToggle: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    var body: some View {
        Button {
            Haptics.medium()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
                store.profile.isNight.toggle()
            }
        } label: {
            Image(systemName: p.isNight ? "moon.stars.fill" : "sun.max.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(p.isNight ? p.glow : p.primary)
                .rotation3DEffect(.degrees(p.isNight ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                .scaleEffect(x: p.isNight ? -1 : 1)
                .frame(width: 44, height: 44)
                .background(p.card, in: .circle)
        }
        .buttonStyle(.bounce)
        .accessibilityLabel(p.isNight ? "Switch to Day mode" : "Switch to Night mode")
    }
}

/// Small "Premium" pill.
struct PremiumBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "crown.fill").font(.system(size: 10, weight: .bold))
            Text("Premium").font(.outfit(11, .bold))
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(RankColors.gold, in: .capsule)
    }
}

/// Number formatting helpers.
extension Double {
    var cal: String { Int(self.rounded()).formatted() }
    var g: String { "\(Int(self.rounded()))g" }
}
