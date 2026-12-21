import SwiftUI

/// The 9-step onboarding questionnaire. Answers persist into `store.profile`
/// as the user goes, so a relaunch resumes with everything intact.
struct OBQuestionsView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var step: Int
    var onExitToLook: () -> Void

    @AppStorage("welcome.step") private var savedStep: Int = 1
    @AppStorage("welcome.ageConfirmed") private var ageConfirmed: Bool = false
    @AppStorage("welcome.targetsTweaked") private var targetsTweaked: Bool = false

    // Seeded text / picker state (seeded once from profile on appear).
    @State private var seeded = false
    @State private var ageText = ""
    @State private var nameDraft = ""
    @State private var weightText = ""
    @State private var caloriesText = ""
    @State private var feet = 5
    @State private var inches = 7
    @State private var cm = 170
    @State private var clampNote: String? = nil
    @State private var direction: Int = 1

    private let totalSteps = 9

    var body: some View {
        VStack(spacing: 0) {
            progressHeader

            ZStack {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        stepView
                            .id(step)
                            .transition(.asymmetric(
                                insertion: .move(edge: direction >= 0 ? .trailing : .leading).combined(with: .opacity),
                                removal: .move(edge: direction >= 0 ? .leading : .trailing).combined(with: .opacity)))
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 24)
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.85), value: step)

            bottomBar
        }
        .onAppear { seedIfNeeded() }
        .onChange(of: step) { _, new in savedStep = new }
    }

    // MARK: Seeding

    private func seedIfNeeded() {
        guard !seeded else { return }
        seeded = true
        let prof = store.profile
        nameDraft = prof.name
        ageText = String(prof.age)
        weightText = UnitFormat.weightValue(prof.weightKg, prof.units).formatted(.number.precision(.fractionLength(0...1)))
        caloriesText = Int(prof.targets.calories).formatted()
        cm = Int(prof.heightCm.rounded())
        let totalInches = Int((prof.heightCm / UnitFormat.cmPerInch).rounded())
        feet = totalInches / 12
        inches = totalInches % 12
    }

    // MARK: Header + progress

    private var progressHeader: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    Haptics.tap()
                    goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(p.text)
                        .frame(width: 40, height: 40)
                        .background(p.card, in: .circle)
                        .overlay(Circle().strokeBorder(p.border, lineWidth: 1))
                }
                .buttonStyle(.bounce)
                .accessibilityLabel(step == 1 ? "Back to Choose your look" : "Back")

                Text("\(step) / \(totalSteps)")
                    .font(.sora(14, .bold))
                    .foregroundStyle(p.muted)
                    .monospacedDigit()
                Spacer()
                ThemeToggle()
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(p.border.opacity(0.6))
                    Capsule().fill(p.gradient)
                        .frame(width: geo.size.width * (Double(step) / Double(totalSteps)))
                        .shadow(color: p.glow.opacity(p.glowOpacity), radius: 8)
                        .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.85), value: step)
                }
            }
            .frame(height: 8)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                goBack()
            } label: {
                Text("Back")
                    .font(.sora(15, .semibold))
                    .foregroundStyle(p.text)
                    .frame(width: 96, height: 52)
                    .background(p.card, in: .capsule)
                    .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
            }
            .buttonStyle(.bounce)
            .opacity(step == 1 ? 0 : 1)
            .disabled(step == 1)
            .accessibilityHidden(step == 1)

            PrimaryButton(title: step == totalSteps ? "Let's go!" : "Next",
                          icon: step == totalSteps ? "sparkles" : "arrow.right",
                          disabled: !canContinue) {
                if step == totalSteps {
                    finish()
                } else {
                    advance()
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 26)
    }

    private func goBack() {
        if step == 1 {
            onExitToLook()
        } else {
            direction = -1
            step -= 1
        }
    }

    private func advance() {
        direction = 1
        // Entering the targets step: refresh from current answers unless the user tweaked them.
        if step + 1 == 8 && !targetsTweaked {
            let computed = TargetMath.compute(profile: store.profile)
            store.obSet { $0.targets = computed.targets }
        }
        // Entering the goal step with a blocked lose goal: fall back to maintain.
        if step + 1 == 7 && store.profile.loseBlocked && store.profile.goal == .lose {
            store.obSet { $0.goal = .maintain }
        }
        step += 1
        savedStep = step
    }

    private func finish() {
        // Final targets: kept tweaks win, otherwise the freshly computed ones.
        if !targetsTweaked {
            let computed = TargetMath.compute(profile: store.profile)
            store.obSet { prof in
                prof.targets = computed.targets
                prof.onboarded = true
            }
        } else {
            store.obSet { $0.onboarded = true }
        }
        store.logWeight(kg: store.profile.weightKg)
        Haptics.success()
        savedStep = 1
        // RootView swaps to the main app once `onboarded` is true.
    }

    // MARK: Validation

    private var ageValue: Int? { Int(ageText.trimmingCharacters(in: .whitespaces)) }

    private var weightKgValue: Double? {
        guard let v = Double(weightText.replacingOccurrences(of: ",", with: ".")) else { return nil }
        return UnitFormat.kg(from: v, store.profile.units)
    }

    private var canContinue: Bool {
        switch step {
        case 2:
            guard let age = ageValue, age >= 18, age <= 120, ageConfirmed else { return false }
            return true
        case 3:
            let h = currentHeightCm
            return (100...250).contains(h)
        case 4:
            guard let kg = weightKgValue else { return false }
            return (30...350).contains(kg)
        default:
            return true
        }
    }

    private var currentHeightCm: Double {
        if store.profile.units == .metric { return Double(cm) }
        let totalInches = feet * 12 + inches
        return Double(totalInches) * UnitFormat.cmPerInch
    }

    // MARK: Step dispatch

    @ViewBuilder
    private var stepView: some View {
        switch step {
        case 1: stepUnits
        case 2: stepAboutYou
        case 3: stepHeight
        case 4: stepWeight
        case 5: stepActivity
        case 6: stepHealth
        case 7: stepGoal
        case 8: stepTargets
        case 9: stepCoach
        default: stepUnits
        }
    }

    // MARK: 1 · Units

    private var stepUnits: some View {
        VStack(alignment: .leading, spacing: 20) {
            ScreenHeader(title: "How do you measure?", subtitle: "You can change this any time in Profile.")
            unitCard(units: .imperial, icon: "ruler", title: "Imperial",
                     example: "154 lb · 5′ 9″", detail: "Pounds, feet & inches, fl oz")
            unitCard(units: .metric, icon: "scalemass", title: "Metric",
                     example: "70 kg · 175 cm", detail: "Kilograms, centimetres, ml")
        }
        .riseIn(0.02)
    }

    private func unitCard(units: Units, icon: String, title: String, example: String, detail: String) -> some View {
        let selected = store.profile.units == units
        return Button {
            Haptics.medium()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                store.obSet { $0.units = units }
                // Keep the weight field speaking the newly chosen unit.
                weightText = UnitFormat.weightValue(store.profile.weightKg, units)
                    .formatted(.number.precision(.fractionLength(0...1)))
                targetsTweaked = false
            }
        } label: {
            HStack(spacing: 16) {
                ZStack {
                    Circle().fill(selected ? AnyShapeStyle(p.gradient) : AnyShapeStyle(p.card))
                        .frame(width: 52, height: 52)
                        .overlay(Circle().strokeBorder(selected ? Color.clear : p.border, lineWidth: 1))
                        .shadow(color: selected ? p.glow.opacity(p.glowOpacity) : .clear, radius: 12)
                    Image(systemName: icon)
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(selected ? Color.white : p.primary)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.sora(19, .bold)).foregroundStyle(p.text)
                    Text(example).font(.sora(15, .semibold)).foregroundStyle(p.muted).monospacedDigit()
                    Text(detail).font(.outfit(13)).foregroundStyle(p.muted)
                }
                Spacer()
                selectionCheck(selected)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.card.opacity(p.isNight ? 0.72 : 0.85),
                        in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(selected ? p.primary : p.border, lineWidth: selected ? 2 : 1)
            }
            .shadow(color: selected ? p.glow.opacity(0.18) : .clear, radius: 14, y: 6)
            .scaleEffect(selected ? 1.01 : 1)
        }
        .buttonStyle(.bounce)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func selectionCheck(_ selected: Bool) -> some View {
        ZStack {
            Circle()
                .fill(selected ? AnyShapeStyle(p.gradient) : AnyShapeStyle(p.card))
                .frame(width: 28, height: 28)
                .overlay(Circle().strokeBorder(selected ? Color.clear : p.border, lineWidth: 1.5))
            if selected {
                Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
            }
        }
    }

    // MARK: 2 · About you

    private var stepAboutYou: some View {
        VStack(alignment: .leading, spacing: 20) {
            ScreenHeader(title: "About you", subtitle: "Just the basics — Omni tunes everything to you.")

            GlassCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text("What should we call you?")
                        .font(.outfit(14, .semibold)).foregroundStyle(p.muted)
                    TextField("Your name", text: $nameDraft)
                        .font(.sora(22, .semibold))
                        .foregroundStyle(p.text)
                        .onChange(of: nameDraft) { _, new in
                            store.obSet { $0.name = new.trimmingCharacters(in: .whitespaces) }
                        }
                }
            }

            GlassCard {
                VStack(spacing: 10) {
                    Text("Your age")
                        .font(.outfit(14, .semibold)).foregroundStyle(p.muted)
                    HStack(spacing: 12) {
                        stepButton(icon: "minus") { adjustAge(by: -1) }
                        TextField("30", text: $ageText)
                            .font(.sora(52, .heavy))
                            .foregroundStyle(p.text)
                            .multilineTextAlignment(.center)
                            .keyboardType(.numberPad)
                            .frame(maxWidth: 150)
                            .onChange(of: ageText) { _, new in
                                let cleaned = String(new.filter(\.isNumber).prefix(3))
                                if cleaned != new { ageText = cleaned }
                                if let v = Int(cleaned), (0...150).contains(v) {
                                    store.obSet { $0.age = v }
                                }
                            }
                        stepButton(icon: "plus") { adjustAge(by: 1) }
                    }
                    if let age = ageValue, age < 18 {
                        Label("Omni is for adults 18 and older.", systemImage: "exclamationmark.triangle.fill")
                            .font(.outfit(14, .semibold))
                            .foregroundStyle(p.warning)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    sexCard(sex: .female, emoji: "♀️", title: "Female")
                    sexCard(sex: .male, emoji: "♂️", title: "Male")
                }
                Text("Used only to estimate your energy use — your targets, nothing else.")
                    .font(.outfit(13)).foregroundStyle(p.muted)
            }

            Button {
                Haptics.tap()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { ageConfirmed.toggle() }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(ageConfirmed ? AnyShapeStyle(p.gradient) : AnyShapeStyle(p.card))
                            .frame(width: 28, height: 28)
                            .overlay(Circle().strokeBorder(ageConfirmed ? Color.clear : p.border, lineWidth: 1.5))
                        if ageConfirmed {
                            Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                        }
                    }
                    Text("I confirm I'm 18 or older")
                        .font(.sora(16, .semibold)).foregroundStyle(p.text)
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(p.card.opacity(p.isNight ? 0.72 : 0.85),
                            in: .rect(cornerRadius: Radius.small, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(ageConfirmed ? p.primary.opacity(0.55) : p.border, lineWidth: 1)
                }
            }
            .buttonStyle(.bounce)
            .accessibilityAddTraits(ageConfirmed ? [.isSelected] : [])
        }
        .riseIn(0.02)
    }

    private func adjustAge(by delta: Int) {
        Haptics.tap()
        let current = ageValue ?? store.profile.age
        let next = min(max(current + delta, 0), 150)
        ageText = String(next)
        store.obSet { $0.age = next }
    }

    private func stepButton(icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(p.primary)
                .frame(width: 46, height: 46)
                .background(p.gradient.opacity(0.14), in: .circle)
                .overlay(Circle().strokeBorder(p.primary.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(.bounce)
    }

    private func sexCard(sex: Sex, emoji: String, title: String) -> some View {
        let selected = store.profile.sex == sex
        return Button {
            Haptics.medium()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                store.obSet { $0.sex = sex }
                targetsTweaked = false
            }
        } label: {
            VStack(spacing: 6) {
                Text(emoji).font(.system(size: 26))
                Text(title).font(.sora(17, .bold)).foregroundStyle(p.text)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(selected ? AnyShapeStyle(p.gradient.opacity(0.18)) : AnyShapeStyle(p.card.opacity(p.isNight ? 0.72 : 0.85)),
                        in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(selected ? p.primary : p.border, lineWidth: selected ? 2 : 1)
            }
            .shadow(color: selected ? p.glow.opacity(0.18) : .clear, radius: 12, y: 6)
            .scaleEffect(selected ? 1.02 : 1)
        }
        .buttonStyle(.bounce)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: 3 · Height

    private var stepHeight: some View {
        VStack(alignment: .leading, spacing: 20) {
            ScreenHeader(title: "How tall are you?", subtitle: "Used with your weight and age to estimate your daily energy.")

            GlassCard {
                VStack(spacing: 8) {
                    Text(UnitFormat.height(currentHeightCm, store.profile.units))
                        .font(.sora(34, .heavy)).foregroundStyle(p.text).monospacedDigit()
                    if store.profile.units == .metric {
                        Text("\(Int(currentHeightCm.rounded())) cm")
                            .font(.outfit(14, .semibold)).foregroundStyle(p.muted)
                    } else {
                        Text("\(Int(currentHeightCm.rounded())) cm")
                            .font(.outfit(14, .semibold)).foregroundStyle(p.muted)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 6)

                if store.profile.units == .imperial {
                    HStack(spacing: 8) {
                        VStack(spacing: 2) {
                            Text("Feet").font(.outfit(13, .semibold)).foregroundStyle(p.muted)
                            Picker("Feet", selection: $feet) {
                                ForEach(3...8, id: \.self) { Text("\($0)′").tag($0) }
                            }
                            .pickerStyle(.wheel)
                            .frame(height: 120)
                            .clipped()
                        }
                        VStack(spacing: 2) {
                            Text("Inches").font(.outfit(13, .semibold)).foregroundStyle(p.muted)
                            Picker("Inches", selection: $inches) {
                                ForEach(0...11, id: \.self) { Text("\($0)″").tag($0) }
                            }
                            .pickerStyle(.wheel)
                            .frame(height: 120)
                            .clipped()
                        }
                    }
                    .onChange(of: feet) { _, _ in persistHeight() }
                    .onChange(of: inches) { _, _ in persistHeight() }
                } else {
                    Picker("Height in centimetres", selection: $cm) {
                        ForEach(100...250, id: \.self) { Text("\($0) cm").tag($0) }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 150)
                    .clipped()
                    .onChange(of: cm) { _, _ in persistHeight() }
                }

                if !(100...250).contains(currentHeightCm) {
                    Label("Height needs to be between 100 and 250 cm.", systemImage: "exclamationmark.triangle.fill")
                        .font(.outfit(14, .semibold)).foregroundStyle(p.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .riseIn(0.02)
    }

    private func persistHeight() {
        let value = currentHeightCm
        store.obSet { $0.heightCm = value }
        targetsTweaked = false
    }

    // MARK: 4 · Weight

    private var stepWeight: some View {
        VStack(alignment: .leading, spacing: 20) {
            ScreenHeader(title: "What do you weigh now?",
                         subtitle: "Just a rough number is fine. You can refine it any time.")

            GlassCard {
                VStack(spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        stepButton(icon: "minus") { adjustWeight(by: -1) }
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            TextField("70", text: $weightText)
                                .font(.sora(56, .heavy))
                                .foregroundStyle(p.text)
                                .multilineTextAlignment(.center)
                                .keyboardType(.decimalPad)
                                .frame(maxWidth: 180)
                                .onChange(of: weightText) { _, new in
                                    let cleaned = String(new.filter { $0.isNumber || $0 == "." || $0 == "," }.prefix(7))
                                    if cleaned != new { weightText = cleaned }
                                    if let kg = weightKgValue, (10...600).contains(kg) {
                                        store.obSet { $0.weightKg = kg }
                                        targetsTweaked = false
                                    }
                                }
                            Text(UnitFormat.weightUnit(store.profile.units))
                                .font(.sora(20, .bold)).foregroundStyle(p.muted)
                        }
                        stepButton(icon: "plus") { adjustWeight(by: 1) }
                    }

                    VStack(spacing: 6) {
                        Slider(value: Binding(
                            get: { UnitFormat.weightValue(weightKgValue ?? store.profile.weightKg, store.profile.units) },
                            set: { setWeightFromDisplay($0) }
                        ), in: store.profile.units == .metric ? 30...250 : 66...551)
                        .tint(p.primary)
                        HStack {
                            Text(store.profile.units == .metric ? "30" : "66").font(.outfit(12)).foregroundStyle(p.muted)
                            Spacer()
                            Text("Slide or type your weight").font(.outfit(12, .medium)).foregroundStyle(p.muted)
                            Spacer()
                            Text(store.profile.units == .metric ? "250" : "551").font(.outfit(12)).foregroundStyle(p.muted)
                        }
                    }

                    if let kg = weightKgValue, !(30...350).contains(kg) {
                        Label("Weight needs to be between 30 and 350 kg (\(UnitFormat.weight(30, store.profile.units, decimals: 0))–\(UnitFormat.weight(350, store.profile.units, decimals: 0))).",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.outfit(14, .semibold)).foregroundStyle(p.warning)
                            .multilineTextAlignment(.leading)
                    } else if weightText.isEmpty {
                        Text("Enter a weight to continue.")
                            .font(.outfit(14)).foregroundStyle(p.muted)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .riseIn(0.02)
    }

    private func setWeightFromDisplay(_ displayValue: Double) {
        let kg = UnitFormat.kg(from: displayValue, store.profile.units)
        let clamped = min(max(kg, 10), 600)
        store.obSet { $0.weightKg = clamped }
        targetsTweaked = false
        weightText = UnitFormat.weightValue(clamped, store.profile.units)
            .formatted(.number.precision(.fractionLength(0...1)))
    }

    private func adjustWeight(by delta: Double) {
        Haptics.tap()
        let currentKg = weightKgValue ?? store.profile.weightKg
        let stepKg = UnitFormat.kg(from: delta, store.profile.units)
        let next = min(max(currentKg + stepKg, 10), 600)
        store.obSet { $0.weightKg = next }
        targetsTweaked = false
        weightText = UnitFormat.weightValue(next, store.profile.units)
            .formatted(.number.precision(.fractionLength(0...1)))
    }

    // MARK: 5 · Activity

    private var stepActivity: some View {
        VStack(alignment: .leading, spacing: 20) {
            ScreenHeader(title: "How active are you, day to day?",
                         subtitle: "Be honest — this sets your energy baseline. Workouts count separately.")

            VStack(spacing: 10) {
                ForEach(ActivityLevel.allCases, id: \.self) { level in
                    activityRow(level)
                }
            }
        }
        .riseIn(0.02)
    }

    private func activityRow(_ level: ActivityLevel) -> some View {
        let selected = store.profile.activity == level
        return Button {
            Haptics.medium()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                store.obSet { $0.activity = level }
                targetsTweaked = false
            }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(selected ? AnyShapeStyle(p.gradient) : AnyShapeStyle(p.card))
                        .frame(width: 48, height: 48)
                        .overlay(Circle().strokeBorder(selected ? Color.clear : p.border, lineWidth: 1))
                        .shadow(color: selected ? p.glow.opacity(p.glowOpacity) : .clear, radius: 10)
                    Text(level.emoji).font(.system(size: 21))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(level.title).font(.sora(16, .bold)).foregroundStyle(p.text)
                    Text(level.hint).font(.outfit(14)).foregroundStyle(p.muted)
                }
                Spacer()
                selectionCheck(selected)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.card.opacity(p.isNight ? 0.72 : 0.85),
                        in: .rect(cornerRadius: Radius.small, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                    .strokeBorder(selected ? p.primary : p.border, lineWidth: selected ? 2 : 1)
            }
            .shadow(color: selected ? p.glow.opacity(0.16) : .clear, radius: 12, y: 6)
            .scaleEffect(selected ? 1.015 : 1)
        }
        .buttonStyle(.bounce)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: 6 · Health check

    private var stepHealth: some View {
        VStack(alignment: .leading, spacing: 20) {
            ScreenHeader(title: "A quick health check",
                         subtitle: "This keeps your plan safe. We only save a yes/no flag — no details, ever.")

            if store.profile.sex == .female {
                healthQuestion(title: "Pregnant or breastfeeding?",
                               answer: Binding(get: { store.profile.pregnant },
                                               set: { v in store.obSet { $0.pregnant = v } }))
            }
            healthQuestion(title: "A medical condition that affects what you eat?",
                           answer: Binding(get: { store.profile.medical },
                                           set: { v in store.obSet { $0.medical = v } }))
            healthQuestion(title: "A history of disordered eating?",
                           answer: Binding(get: { store.profile.eatingDisorder },
                                           set: { v in store.obSet { $0.eatingDisorder = v } }))

            if store.profile.healthCaution {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(p.warning)
                    Text("Thanks for telling us. Omni will keep your targets at maintenance and skip weight-loss goals — a doctor can help you set something safer.")
                        .font(.outfit(14)).foregroundStyle(p.muted)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(p.warning.opacity(0.1), in: .rect(cornerRadius: Radius.small, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(p.warning.opacity(0.4), lineWidth: 1)
                }
            }
        }
        .riseIn(0.02)
        .onAppear {
            if store.profile.sex != .female {
                store.obSet { $0.pregnant = .no }
            }
        }
    }

    private func healthQuestion(title: String, answer: Binding<HealthAnswer>) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.sora(16, .semibold)).foregroundStyle(p.text)
                HStack(spacing: 8) {
                    ForEach(HealthAnswer.allCases, id: \.self) { option in
                        let selected = answer.wrappedValue == option
                        Button {
                            Haptics.tap()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                answer.wrappedValue = option
                            }
                        } label: {
                            Text(option.label)
                                .font(.outfit(14, selected ? .bold : .medium))
                                .foregroundStyle(selected ? Color.white : p.text)
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(selected ? AnyShapeStyle(p.gradient) : AnyShapeStyle(p.card),
                                            in: .capsule)
                                .overlay(Capsule().strokeBorder(selected ? Color.clear : p.border, lineWidth: 1))
                                .shadow(color: selected ? p.glow.opacity(0.25) : .clear, radius: 8)
                        }
                        .buttonStyle(.bounce)
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: 7 · Goal

    private var stepGoal: some View {
        VStack(alignment: .leading, spacing: 20) {
            ScreenHeader(title: "What's your goal?",
                         subtitle: "Omni will set your daily calories around it. You can change your mind any time.")

            if !store.profile.loseBlocked {
                goalRow(goal: .lose, emoji: "📉", title: "Lose weight",
                        detail: "A gentle deficit, capped at about 1% of your weight a week.")
            } else {
                // Lose is hidden for safety — explain kindly instead.
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "heart.text.square")
                            .font(.system(size: 18, weight: .semibold)).foregroundStyle(p.warning)
                        Text("Weight loss isn't offered right now")
                            .font(.sora(16, .bold)).foregroundStyle(p.text)
                    }
                    Text(TargetMath.blockedReason(healthCaution: store.profile.healthCaution,
                                                  bmi: store.profile.bmi)
                         ?? "Omni keeps you at maintenance for now.")
                        .font(.outfit(14)).foregroundStyle(p.muted)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(p.warning.opacity(0.1), in: .rect(cornerRadius: Radius.card, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(p.warning.opacity(0.4), lineWidth: 1)
                }
            }

            goalRow(goal: .maintain, emoji: "⚖️", title: "Stay the same",
                    detail: "Hold steady, build strength, feel good.")
            goalRow(goal: .gain, emoji: "💪", title: "Gain weight",
                    detail: "A small surplus to build muscle and momentum.")
        }
        .riseIn(0.02)
    }

    private func goalRow(goal: Goal, emoji: String, title: String, detail: String) -> some View {
        let selected = store.profile.goal == goal
        return Button {
            Haptics.medium()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                store.obSet { $0.goal = goal }
                targetsTweaked = false
            }
        } label: {
            HStack(spacing: 16) {
                ZStack {
                    Circle().fill(selected ? AnyShapeStyle(p.gradient) : AnyShapeStyle(p.card))
                        .frame(width: 54, height: 54)
                        .overlay(Circle().strokeBorder(selected ? Color.clear : p.border, lineWidth: 1))
                        .shadow(color: selected ? p.glow.opacity(p.glowOpacity) : .clear, radius: 12)
                    Text(emoji).font(.system(size: 24))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.sora(18, .bold)).foregroundStyle(p.text)
                    Text(detail).font(.outfit(14)).foregroundStyle(p.muted)
                }
                Spacer()
                selectionCheck(selected)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.card.opacity(p.isNight ? 0.72 : 0.85),
                        in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(selected ? p.primary : p.border, lineWidth: selected ? 2 : 1)
            }
            .shadow(color: selected ? p.glow.opacity(0.18) : .clear, radius: 14, y: 6)
            .scaleEffect(selected ? 1.01 : 1)
        }
        .buttonStyle(.bounce)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: 8 · Daily targets

    private var computedTargets: TargetMath.Result {
        TargetMath.compute(profile: store.profile)
    }

    private var displayedTargets: Targets {
        targetsTweaked ? store.profile.targets : computedTargets.targets
    }

    private var stepTargets: some View {
        VStack(alignment: .leading, spacing: 20) {
            ScreenHeader(title: "Your daily targets",
                         subtitle: "Based on your body, activity and goal. Tweak the calories if you like — Omni keeps them safe.")

            GlassCard {
                VStack(spacing: 16) {
                    VStack(spacing: 4) {
                        Text(displayedTargets.calories.cal)
                            .font(.sora(48, .heavy)).foregroundStyle(p.text).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6).allowsTightening(true)
                        Text("calories a day").font(.outfit(15, .medium)).foregroundStyle(p.muted)
                    }

                    HStack(spacing: 10) {
                        macroTile(label: "Protein", value: displayedTargets.protein, color: p.protein)
                        macroTile(label: "Carbs", value: displayedTargets.carbs, color: p.carbs)
                        macroTile(label: "Fat", value: displayedTargets.fat, color: p.fat)
                    }

                    Text("BMR \(computedTargets.bmr.cal) · TDEE \(computedTargets.tdee.cal)")
                        .font(.outfit(13, .medium)).foregroundStyle(p.muted).monospacedDigit()

                    if let reason = computedTargets.loseBlockedReason {
                        Text(reason)
                            .font(.outfit(13)).foregroundStyle(p.warning)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            GlassCard {
                VStack(spacing: 12) {
                    Text("Adjust calories").font(.sora(16, .bold)).foregroundStyle(p.text)
                    HStack(spacing: 12) {
                        stepButton(icon: "minus") { adjustCalories(by: -50) }
                        TextField("2000", text: $caloriesText)
                            .font(.sora(26, .bold)).foregroundStyle(p.text)
                            .multilineTextAlignment(.center)
                            .keyboardType(.numberPad)
                            .frame(maxWidth: 140)
                            .onChange(of: caloriesText) { _, new in
                                let cleaned = String(new.filter(\.isNumber).prefix(5))
                                if cleaned != new { caloriesText = cleaned }
                            }
                        stepButton(icon: "plus") { adjustCalories(by: 50) }
                    }
                    Button("Apply") {
                        if let v = Double(caloriesText.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "")) {
                            applyCalories(v)
                        }
                    }
                    .font(.outfit(15, .bold)).foregroundStyle(p.primary)
                    .buttonStyle(.bounce)
                    .disabled(Double(caloriesText) == nil)

                    if let clampNote {
                        Text(clampNote)
                            .font(.outfit(13, .semibold)).foregroundStyle(p.warning)
                            .multilineTextAlignment(.center)
                    }
                    Text("Calories are clamped to safe limits — never below \(Int(TargetMath.minCalories(for: store.profile.sex)).formatted()), never more than about 1% of body weight lost per week.")
                        .font(.outfit(12)).foregroundStyle(p.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .riseIn(0.02)
        .onAppear {
            caloriesText = Int(displayedTargets.calories).formatted()
        }
    }

    private func macroTile(label: String, value: Double, color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(Int(value.rounded()))g")
                .font(.sora(19, .bold)).foregroundStyle(color).monospacedDigit()
            Text(label).font(.outfit(13, .medium)).foregroundStyle(p.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(color.opacity(0.12), in: .rect(cornerRadius: Radius.small, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                .strokeBorder(color.opacity(0.35), lineWidth: 1)
        }
    }

    private func adjustCalories(by delta: Double) {
        let base = Double(caloriesText.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "")) ?? displayedTargets.calories
        applyCalories(base + delta)
    }

    private func applyCalories(_ raw: Double) {
        Haptics.medium()
        let effectiveGoal = (store.profile.goal == .lose && store.profile.loseBlocked)
            ? Goal.maintain : store.profile.goal
        let (value, note) = TargetMath.clampCalories(raw, profile: store.profile)
        let macros = TargetMath.macros(calories: value, kg: store.profile.weightKg, goal: effectiveGoal)
        store.obSet { $0.targets = macros }
        targetsTweaked = true
        clampNote = note
        caloriesText = Int(value).formatted()
    }

    // MARK: 9 · AI coach

    private var stepCoach: some View {
        VStack(alignment: .leading, spacing: 20) {
            ScreenHeader(title: "Pick your AI coach",
                         subtitle: "Same brain, four personalities. Switch any time in Profile.")

            VStack(spacing: 12) {
                ForEach(CoachStyle.allCases, id: \.self) { style in
                    coachRow(style)
                }
            }
        }
        .riseIn(0.02)
    }

    private func coachRow(_ style: CoachStyle) -> some View {
        let selected = store.profile.coach == style
        return Button {
            Haptics.medium()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                store.obSet { $0.coach = style }
            }
        } label: {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    Circle().fill(selected ? AnyShapeStyle(p.gradient) : AnyShapeStyle(p.card))
                        .frame(width: 50, height: 50)
                        .overlay(Circle().strokeBorder(selected ? Color.clear : p.border, lineWidth: 1))
                        .shadow(color: selected ? p.glow.opacity(p.glowOpacity) : .clear, radius: 12)
                    Text(style.emoji).font(.system(size: 23))
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(style.name).font(.sora(17, .bold)).foregroundStyle(p.text)
                        if selected { selectionCheck(true) }
                    }
                    Text(style.tagline).font(.outfit(14)).foregroundStyle(p.muted)
                    // Sample line as a little chat bubble.
                    Text(style.sample)
                        .font(.outfit(14, .medium))
                        .foregroundStyle(p.text)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(p.gradient.opacity(selected ? 0.18 : 0.1),
                                    in: .rect(cornerRadius: 14, style: .continuous))
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.card.opacity(p.isNight ? 0.72 : 0.85),
                        in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(selected ? p.primary : p.border, lineWidth: selected ? 2 : 1)
            }
            .shadow(color: selected ? p.glow.opacity(0.16) : .clear, radius: 14, y: 6)
            .scaleEffect(selected ? 1.01 : 1)
        }
        .buttonStyle(.bounce)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
