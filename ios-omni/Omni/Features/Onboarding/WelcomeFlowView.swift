import SwiftUI

// MARK: - Persist helper (partial answers land in store.profile as the user goes)

extension OmniStore {
    func obSet(_ mutate: (inout UserProfile) -> Void) {
        var p = profile
        mutate(&p)
        profile = p
    }
}

// MARK: - Flow stages

enum WelcomeStage: String {
    case landing, consent, disclaimer, look, questions
}

struct WelcomeFlowView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage("welcome.stage") private var savedStageRaw: String = ""
    @AppStorage("welcome.step") private var savedStep: Int = 1

    @State private var stage: WelcomeStage = .landing
    @State private var step: Int = 1
    @State private var showSignInSoon = false
    @State private var showLegal = false

    private var currentStage: WelcomeStage { stage }
    private var isFirstQuestionsStep: Bool { step == 1 }

    var body: some View {
        ZStack {
            AuroraBackground()

            Group {
                switch currentStage {
                case .landing:
                    landing
                case .consent:
                    consentScreen
                case .disclaimer:
                    disclaimerScreen
                case .look:
                    lookScreen
                case .questions:
                    OBQuestionsView(step: $step) { goBackToLook() }
                }
            }
            .transition(.asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)))
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.85), value: stage)
        .sheet(isPresented: $showSignInSoon) { signInSoonSheet }
        .sheet(isPresented: $showLegal) { legalSheet }
        .onAppear { restoreStage() }
    }

    // MARK: Resume

    private func restoreStage() {
        if let saved = WelcomeStage(rawValue: savedStageRaw), !savedStageRaw.isEmpty {
            stage = saved
            step = min(max(savedStep, 1), 9)
            // Never resume into a finished gate.
            if saved == .consent && store.profile.consent.isCurrent {
                go(.disclaimer)
            }
            return
        }
        // Legacy / first run: honour whatever consent already says.
        if store.profile.consent.isCurrent && store.profile.disclaimerAccepted {
            go(.look)
        } else if store.profile.consent.isCurrent {
            go(.disclaimer)
        } else {
            go(.landing)
        }
    }

    private func go(_ new: WelcomeStage) {
        stage = new
        savedStageRaw = new.rawValue
        if new == .questions { savedStep = step }
    }

    private func goBackToLook() {
        step = 1
        savedStep = 1
        go(.look)
    }

    private func advanceFromLanding() {
        Haptics.tap()
        if store.profile.consent.isCurrent {
            go(store.profile.disclaimerAccepted ? .look : .disclaimer)
        } else {
            go(.consent)
        }
    }

    // MARK: - Landing

    private var landing: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    ThemeToggle()
                }
                .padding(.top, 8)

                heroOrbs
                    .padding(.top, 24)
                    .padding(.bottom, 8)

                Text("Your whole fitness life.\nOne app.")
                    .font(.sora(34, .heavy))
                    .foregroundStyle(p.text)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 24)

                Text("Eat smarter, train stronger, sleep deeper —\nwith an AI coach in your corner.")
                    .font(.outfit(16))
                    .foregroundStyle(p.muted)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
                    .padding(.horizontal, 32)

                VStack(spacing: 10) {
                    valueRow(icon: "camera.fill", title: "Snap a photo to log food",
                             subtitle: "Point at your plate. Omni does the math.")
                    valueRow(icon: "sparkles", title: "An AI coach that knows you",
                             subtitle: "A friendly nudge, in the voice you pick.")
                    valueRow(icon: "dumbbell.fill", title: "Workout plans that adapt",
                             subtitle: "Built around your equipment and level.")
                    valueRow(icon: "figure.run", title: "Runs, tracked live",
                             subtitle: "Routes, splits and a route home.")
                    valueRow(icon: "bed.double.fill", title: "Sleep, without the guesswork",
                             subtitle: "Log the night, wake up to a plan.")
                }
                .padding(.top, 28)
                .padding(.horizontal, 20)

                PrimaryButton(title: "Get started", icon: "arrow.right") {
                    advanceFromLanding()
                }
                .padding(.top, 30)
                .padding(.horizontal, 20)

                SecondaryButton(title: "I have an account") {
                    Haptics.tap()
                    showSignInSoon = true
                }
                .padding(.top, 12)
                .padding(.horizontal, 20)

                Text("Your data stays on this iPhone. No account needed to start.")
                    .font(.outfit(13, .medium))
                    .foregroundStyle(p.muted)
                    .padding(.top, 18)
                    .padding(.bottom, 36)
            }
        }
        .riseIn(0.05)
    }

    /// Animated aurora orbs behind the logo — pure SwiftUI, no assets.
    private var heroOrbs: some View {
        OrbHero()
    }

    private func valueRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(p.gradient.opacity(0.9))
                    .frame(width: 44, height: 44)
                    .shadow(color: p.glow.opacity(p.glowOpacity), radius: 10, y: 4)
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.sora(16, .bold)).foregroundStyle(p.text)
                Text(subtitle).font(.outfit(14)).foregroundStyle(p.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(p.card.opacity(p.isNight ? 0.65 : 0.85), in: .rect(cornerRadius: Radius.small, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                .strokeBorder(p.border, lineWidth: 1)
        }
    }

    // MARK: - Consent

    @State private var consentAdult = false
    @State private var consentTerms = false
    @State private var consentHealth = false

    private var allConsented: Bool { consentAdult && consentTerms && consentHealth }

    private var consentScreen: some View {
        VStack(spacing: 0) {
            OBTopBar(title: "Welcome to Omni") { go(.landing) }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(title: "A few promises\nbefore we begin",
                                 subtitle: "Omni works with personal health information, so we ask for three simple things.")
                        .padding(.top, 12)

                    consentRow(checked: $consentAdult,
                               title: "I'm 18 or older",
                               detail: "Omni is made for adults.")
                    consentRow(checked: $consentTerms,
                               title: "I agree to the Terms and Privacy Policy",
                               detail: "How Omni handles your information, in plain English.",
                               showsLegalLink: true)
                    consentRow(checked: $consentHealth,
                               title: "I consent to Omni processing my health data",
                               detail: "Your age, weight, food and workouts — only to run your plan.")

                    GlassCard {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(p.primary)
                            Text("Your answers are saved on this iPhone. You can delete everything any time in Profile.")
                                .font(.outfit(14))
                                .foregroundStyle(p.muted)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }

            PrimaryButton(title: "Continue", icon: "arrow.right", disabled: !allConsented) {
                store.obSet { prof in
                    prof.consent.adult = true
                    prof.consent.terms = true
                    prof.consent.health = true
                    prof.consent.adultVersion = Consent.currentAdult
                    prof.consent.termsVersion = Consent.currentTerms
                    prof.consent.healthVersion = Consent.currentHealth
                    prof.consent.acceptedAt = .now
                }
                Haptics.success()
                go(.disclaimer)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .riseIn(0.05)
    }

    private func consentRow(checked: Binding<Bool>, title: String, detail: String, showsLegalLink: Bool = false) -> some View {
        Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { checked.wrappedValue.toggle() }
        } label: {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(checked.wrappedValue ? AnyShapeStyle(p.gradient) : AnyShapeStyle(p.card))
                        .frame(width: 28, height: 28)
                        .overlay(Circle().strokeBorder(checked.wrappedValue ? Color.clear : p.border, lineWidth: 1.5))
                    if checked.wrappedValue {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.sora(16, .semibold)).foregroundStyle(p.text)
                    Text(detail).font(.outfit(14)).foregroundStyle(p.muted)
                    if showsLegalLink {
                        Button("Read the summary") {
                            Haptics.tap()
                            showLegal = true
                        }
                        .font(.outfit(14, .semibold))
                        .foregroundStyle(p.primary)
                        .buttonStyle(.bounce)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.card.opacity(p.isNight ? 0.72 : 0.85),
                        in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(checked.wrappedValue ? p.primary.opacity(0.55) : p.border, lineWidth: 1)
            }
            .shadow(color: checked.wrappedValue ? p.glow.opacity(0.18) : .clear, radius: 14, y: 6)
        }
        .buttonStyle(.bounce)
        .accessibilityAddTraits(checked.wrappedValue ? [.isSelected] : [])
    }

    // MARK: - Disclaimer

    private var disclaimerScreen: some View {
        VStack(spacing: 0) {
            OBTopBar(title: "Before you start") {
                go(store.profile.consent.isCurrent ? .consent : .landing)
            }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(title: "Omni is not\nmedical advice",
                                 subtitle: "It's a fitness companion, not a clinician.")
                        .padding(.top, 12)

                    GlassCard {
                        VStack(spacing: 18) {
                            disclaimerRow(icon: "stethoscope",
                                          title: "See a doctor for medical issues",
                                          detail: "If you feel unwell, have pain, or manage a condition, talk to a healthcare professional before changing how you eat or train.")
                            disclaimerRow(icon: "sparkles",
                                          title: "AI can make mistakes",
                                          detail: "Food estimates, plans and coach tips are generated by AI and may be wrong. Use your judgement — and a label beats a guess.")
                            disclaimerRow(icon: "heart.text.square",
                                          title: "Listen to your body",
                                          detail: "Rest when you need to, stop if something hurts, and keep Omni's targets as guidance, not rules.")
                        }
                    }

                    Text("By continuing you agree to use Omni at your own discretion and to seek professional advice where it matters.")
                        .font(.outfit(13))
                        .foregroundStyle(p.muted)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }

            PrimaryButton(title: "I understand", icon: "checkmark") {
                store.obSet { $0.disclaimerAccepted = true }
                Haptics.success()
                go(.look)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .riseIn(0.05)
    }

    private func disclaimerRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle().fill(p.gradient.opacity(0.18)).frame(width: 42, height: 42)
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(p.primary)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.sora(16, .semibold)).foregroundStyle(p.text)
                Text(detail).font(.outfit(14)).foregroundStyle(p.muted)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Choose your look

    private var lookScreen: some View {
        VStack(spacing: 0) {
            OBTopBar(title: "Make it yours") { go(.disclaimer) }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    ScreenHeader(title: "Choose your look",
                                 subtitle: "Day is bright and clean. Night is deep black with a violet glow. You can switch any time.")
                        .padding(.top, 12)

                    HStack(spacing: 14) {
                        lookCard(palette: .day, title: "Day", detail: "Bright & clean",
                                 selected: !store.profile.isNight) {
                            store.obSet { $0.isNight = false }
                        }
                        lookCard(palette: .night, title: "Night", detail: "Deep & glowing",
                                 selected: store.profile.isNight) {
                            store.obSet { $0.isNight = true }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }

            PrimaryButton(title: "Looks good", icon: "arrow.right") {
                Haptics.tap()
                step = 1
                savedStep = 1
                go(.questions)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .riseIn(0.05)
    }

    private func lookCard(palette pal: Palette, title: String, detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.medium()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { action() }
        } label: {
            VStack(spacing: 12) {
                // Mini app mockup drawn with the candidate palette itself.
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Circle().stroke(pal.gradient, lineWidth: 3).frame(width: 16, height: 16)
                        RoundedRectangle(cornerRadius: 4).fill(pal.text.opacity(0.75)).frame(width: 52, height: 7)
                        Spacer()
                        Circle().fill(pal.primary.opacity(0.25)).frame(width: 16, height: 16)
                    }
                    HStack(spacing: 10) {
                        ZStack {
                            Circle().stroke(pal.border, lineWidth: 5).frame(width: 44, height: 44)
                            Circle().trim(from: 0, to: 0.72)
                                .stroke(pal.gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .frame(width: 44, height: 44)
                            RoundedRectangle(cornerRadius: 3).fill(pal.text).frame(width: 14, height: 5)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            RoundedRectangle(cornerRadius: 4).fill(pal.text.opacity(0.8)).frame(maxWidth: 52, alignment: .leading).frame(height: 8)
                            RoundedRectangle(cornerRadius: 4).fill(pal.muted.opacity(0.7)).frame(maxWidth: 38, alignment: .leading).frame(height: 6)
                            Capsule().fill(pal.gradient).frame(maxWidth: 44, alignment: .leading).frame(height: 12)
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 8).fill(pal.card)
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(pal.border, lineWidth: 1))
                                .frame(height: 26)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .background(pal.background, in: .rect(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(pal.border, lineWidth: 1)
                }
                .shadow(color: pal.glow.opacity(pal.isNight ? 0.35 : 0.12), radius: selected ? 16 : 6, y: 6)

                VStack(spacing: 2) {
                    Text(title).font(.sora(18, .bold)).foregroundStyle(p.text)
                    Text(detail).font(.outfit(13)).foregroundStyle(p.muted)
                }
                if selected {
                    Label("Selected", systemImage: "checkmark.circle.fill")
                        .font(.outfit(13, .bold))
                        .foregroundStyle(p.primary)
                } else {
                    Text("Tap to preview").font(.outfit(13, .medium)).foregroundStyle(p.muted.opacity(0.7))
                        .frame(height: 18)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(p.card.opacity(p.isNight ? 0.72 : 0.85),
                        in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(selected ? p.primary : p.border, lineWidth: selected ? 2 : 1)
            }
            .scaleEffect(1)
            .shadow(color: selected ? p.glow.opacity(0.22) : .clear, radius: 16, y: 8)
        }
        .buttonStyle(.bounce)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: - Sheets

    private var signInSoonSheet: some View {
        ZStack {
            AuroraBackground()
            VStack(spacing: 18) {
                Spacer()
                OmniLogo(size: 84)
                Text("Accounts are coming soon")
                    .font(.sora(26, .heavy)).foregroundStyle(p.text)
                    .multilineTextAlignment(.center)
                Text("Sign-in and sync across devices are on the way. For now, everything you log stays privately on this iPhone — nothing to set up, nothing to lose.")
                    .font(.outfit(16)).foregroundStyle(p.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
                PrimaryButton(title: "Got it", icon: "checkmark") { showSignInSoon = false }
                Spacer()
            }
            .padding(.horizontal, 28)
        }
        .environment(store)
        .environment(\.palette, store.palette)
        .presentationDetents([.medium])
    }

    private var legalSheet: some View {
        ZStack {
            AuroraBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Terms & Privacy — summary")
                            .font(.sora(22, .heavy)).foregroundStyle(p.text)
                        Spacer()
                        Button { showLegal = false } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(p.text)
                                .frame(width: 36, height: 36)
                                .background(p.card, in: .circle)
                                .overlay(Circle().strokeBorder(p.border, lineWidth: 1))
                        }
                        .buttonStyle(.bounce)
                    }
                    .padding(.top, 20)

                    legalSection("Your data stays yours",
                                 "Omni saves your profile, food, workouts, weight and sleep on this device. When accounts arrive, sync will be opt-in and your on-device data stays deleteable with one tap in Profile.")
                    legalSection("Health information",
                                 "With your consent, Omni uses age, sex, height, weight and health yes/no answers only to estimate energy needs and keep targets safe. It is never sold, and it is not medical advice.")
                    legalSection("AI features",
                                 "Photos and text you send to AI features are processed to produce your estimate or plan. AI can be wrong — check labels for anything that matters, and report anything that looks off.")
                    legalSection("The fine print, in short",
                                 "Use Omni at your own discretion, stop and seek professional advice for pain or medical concerns, and make sure your information is accurate. Full legal documents will live in Profile before accounts launch.")
                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 22)
            }
        }
        .environment(store)
        .environment(\.palette, store.palette)
        .presentationDetents([.large])
    }

    private func legalSection(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.sora(16, .bold)).foregroundStyle(p.text)
            Text(body).font(.outfit(15)).foregroundStyle(p.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.card.opacity(p.isNight ? 0.72 : 0.85),
                    in: .rect(cornerRadius: Radius.small, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                .strokeBorder(p.border, lineWidth: 1)
        }
    }
}

// MARK: - Top bar with back chevron

struct OBTopBar: View {
    @Environment(\.palette) private var p
    let title: String
    var backAction: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            if let backAction {
                Button {
                    Haptics.tap()
                    backAction()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(p.text)
                        .frame(width: 40, height: 40)
                        .background(p.card, in: .circle)
                        .overlay(Circle().strokeBorder(p.border, lineWidth: 1))
                }
                .buttonStyle(.bounce)
                .accessibilityLabel("Back")
            }
            Text(title).font(.sora(16, .bold)).foregroundStyle(p.text)
            Spacer()
            ThemeToggle()
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }
}

// MARK: - Animated hero orbs + logo

private struct OrbHero: View {
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    var body: some View {
        ZStack {
            Circle()
                .fill(p.primary.opacity(p.isNight ? 0.5 : 0.28))
                .frame(width: 150, height: 150)
                .blur(radius: 34)
                .offset(x: drift ? -52 : -34, y: drift ? -18 : -6)
            Circle()
                .fill(p.glow.opacity(p.isNight ? 0.45 : 0.3))
                .frame(width: 130, height: 130)
                .blur(radius: 30)
                .offset(x: drift ? 48 : 30, y: drift ? 14 : 26)
            Circle()
                .fill(p.gradient)
                .frame(width: 64, height: 64)
                .opacity(p.isNight ? 0.25 : 0.15)
                .blur(radius: 16)
                .offset(y: drift ? -26 : -14)
            OmniLogo(size: 118)
        }
        .frame(height: 168)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 4.5).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
    }
}
