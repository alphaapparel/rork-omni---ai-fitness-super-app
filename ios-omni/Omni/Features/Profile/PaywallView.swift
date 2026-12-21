import SwiftUI

// MARK: - Paywall

struct PaywallView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var yearly = true
    @State private var note: String? = nil
    @State private var legal: ProfileLegalPageKind? = nil
    @State private var glowPulse = false

    private var benefits: [(String, String, String)] = [
        ("camera.fill", "10 photo scans a day", "plus unlimited barcode and Type it logging"),
        ("bubble.left.and.bubble.right.fill", "100 coach messages a day", "including logging and editing food by chat"),
        ("dumbbell.fill", "Workout and meal plans", "you can edit by chat, any time"),
        ("calendar.badge.clock", "Weekly coach check-ins", "a look back at your week, every week"),
        ("chart.line.uptrend.xyaxis", "Full Progress history", "every chart, every range, forever"),
        ("infinity", "Unlimited runs", "no caps on your runs or their history"),
    ]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    topBar
                    hero.riseIn(0)
                    benefitsCard.riseIn(0.07)
                    planSelector.riseIn(0.12)
                    if let note {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "sparkles").foregroundStyle(p.primary)
                            Text(note).font(.outfit(14, .medium)).foregroundStyle(p.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(14)
                        .background(p.primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.primary.opacity(0.35), lineWidth: 1))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    PrimaryButton(title: "Start free trial", icon: "crown.fill") {
                        Haptics.tap()
                        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8)) {
                            note = "Subscriptions go live in the next update — thanks for your patience. Everything free stays free meanwhile 💜"
                        }
                    }
                    Text(yearly ? "7-day free trial, then $59.99/year. Cancel anytime." : "7-day free trial, then $9.99/month. Cancel anytime.")
                        .font(.outfit(13)).foregroundStyle(p.muted)
                        .frame(maxWidth: .infinity, alignment: .center)
                    SecondaryButton(title: "Restore Purchases", icon: "arrow.counterclockwise") {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8)) {
                            note = "Purchases arrive in the next update — restored purchases will appear here automatically."
                        }
                    }
                    legalLinks
                    Text("Food data from Open Food Facts.").font(.outfit(11)).foregroundStyle(p.muted)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 28)
            }
        }
        .environment(store).environment(\.palette, store.palette)
        .sheet(item: $legal) { kind in ProfileLegalSheet(kind: kind) }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { glowPulse = true }
        }
    }

    private var topBar: some View {
        HStack {
            HStack(spacing: 6) {
                OmniLogo(size: 26)
                Text("Omni").font(.sora(16, .bold)).foregroundStyle(p.text)
            }
            Spacer()
            Button { Haptics.tap(); dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                    .foregroundStyle(p.muted).frame(width: 40, height: 40)
                    .background(p.card, in: .circle)
                    .overlay(Circle().strokeBorder(p.border, lineWidth: 1))
            }.buttonStyle(.bounce).accessibilityLabel("Close")
        }
    }

    private var hero: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [p.glow.opacity(glowPulse ? 0.55 : 0.3), .clear], center: .center, startRadius: 0, endRadius: 110))
                    .frame(width: 190, height: 190)
                OmniLogo(size: 104)
            }
            Text(store.profile.isPremium ? "You’re Premium" : "Omni Premium")
                .font(.sora(36, .heavy)).foregroundStyle(p.text)
                .multilineTextAlignment(.center)
            Text(store.profile.isPremium
                 ? "Everything below is unlocked on this device. Thank you 💜"
                 : "Your coach, unleashed — more scans, more chat, your whole story.")
                .font(.outfit(15)).foregroundStyle(p.muted).multilineTextAlignment(.center)
            if store.profile.isPremium { PremiumBadge() }
        }.frame(maxWidth: .infinity)
    }

    private var benefitsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(benefits.enumerated()), id: \.offset) { idx, b in
                    HStack(spacing: 12) {
                        Image(systemName: b.0).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 40, height: 40).background(p.gradient, in: .circle)
                            .shadow(color: p.glow.opacity(0.4), radius: 8)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(b.1).font(.outfit(15, .bold)).foregroundStyle(p.text)
                            Text(b.2).font(.outfit(13)).foregroundStyle(p.muted)
                        }
                        Spacer()
                    }
                    if idx < benefits.count - 1 { Divider().overlay(p.border.opacity(0.6)) }
                }
            }
        }
    }

    private func planCard(yearlyPlan: Bool, title: String, price: String, per: String, small: String?, badge: String?) -> some View {
        let selected = yearly == yearlyPlan
        return Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { yearly = yearlyPlan }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(title).font(.sora(16, .bold)).foregroundStyle(p.text)
                    Spacer()
                    if let badge {
                        Text(badge).font(.outfit(11, .bold)).foregroundStyle(.black)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(RankColors.gold, in: .capsule)
                    }
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? p.primary : p.muted)
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(price).font(.sora(24, .heavy)).foregroundStyle(p.text)
                    Text(per).font(.outfit(13)).foregroundStyle(p.muted)
                    if let small { Text(small).font(.outfit(12, .semibold)).foregroundStyle(p.primary) }
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(p.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(selected ? p.primary : p.border, lineWidth: selected ? 2 : 1))
            .shadow(color: selected ? p.glow.opacity(p.glowOpacity) : .clear, radius: 14, y: 4)
        }
        .buttonStyle(.bounce)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var planSelector: some View {
        VStack(spacing: 10) {
            planCard(yearlyPlan: true, title: "Yearly", price: "$59.99", per: "/year", small: "$5.00/mo", badge: "Save 50%")
            planCard(yearlyPlan: false, title: "Monthly", price: "$9.99", per: "/month", small: nil, badge: nil)
            Text("7-day free trial, then \(yearly ? "$59.99/year" : "$9.99/month"). Cancel anytime.")
                .font(.outfit(12)).foregroundStyle(p.muted)
        }
    }

    private var legalLinks: some View {
        HStack(spacing: 18) {
            Button { Haptics.tap(); legal = .terms } label: {
                Text("Terms of Use").font(.outfit(13, .semibold)).underline().foregroundStyle(p.muted)
            }.buttonStyle(.bounce)
            Button { Haptics.tap(); legal = .privacy } label: {
                Text("Privacy Policy").font(.outfit(13, .semibold)).underline().foregroundStyle(p.muted)
            }.buttonStyle(.bounce)
        }.frame(maxWidth: .infinity, alignment: .center)
    }
}
