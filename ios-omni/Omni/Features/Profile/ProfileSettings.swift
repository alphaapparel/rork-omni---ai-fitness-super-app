import SwiftUI

// MARK: - Settings tab

enum ProfileSettingsSheet: String, Identifiable {
    case habits, goals, privacy, coach, appearance, units, notifications, subscription, privacyData

    var id: String { rawValue }
}

struct ProfileSettingsTab: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p
    @Environment(\.openURL) private var openURL

    @State private var sheet: ProfileSettingsSheet? = nil

    // Reminder settings (also read by the notifications sheet) so opening
    // Settings reschedules them, as the old Profile screen did on appear.
    @AppStorage("profile.remindFood") private var remindFood = false
    @AppStorage("profile.remindFoodHour") private var remindFoodHour = 12
    @AppStorage("profile.remindFoodMinute") private var remindFoodMinute = 30
    @AppStorage("profile.remindEvening") private var remindEvening = false
    @AppStorage("profile.remindEveningHour") private var remindEveningHour = 20
    @AppStorage("profile.remindEveningMinute") private var remindEveningMinute = 0
    @AppStorage("profile.remindStreak") private var remindStreak = false
    @AppStorage("profile.remindStreakHour") private var remindStreakHour = 19
    @AppStorage("profile.remindStreakMinute") private var remindStreakMinute = 0

    private var profile: UserProfile { store.profile }

    private var anyReminderOn: Bool { remindFood || remindEvening || remindStreak }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            AccountSettingsSection().riseIn(0)

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "You")
                ListCard {
                    NavListRow(icon: "checklist", title: "Habits to track",
                               subtitle: "Habits you tick off each day",
                               value: "\(data.habits.count)") { sheet = .habits }
                    NavListRow(icon: "flag.fill", title: "Goals and dates",
                               subtitle: "Goal dates and your daily targets") { sheet = .goals }
                    NavListRow(icon: "eye.fill", title: "Who sees my activity",
                               subtitle: "Friends or only you",
                               value: data.privacy.activity.title) { sheet = .privacy }
                    NavListRow(emoji: profile.coach.emoji, title: "Coach style",
                               subtitle: profile.coach.tagline,
                               value: profile.coach.name) { sheet = .coach }
                }
            }
            .riseIn(0)

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "App")
                ListCard {
                    NavListRow(icon: profile.isNight ? "moon.fill" : "sun.max.fill", title: "Appearance",
                               subtitle: "Day or night",
                               value: profile.isNight ? "Night" : "Day") { sheet = .appearance }
                    NavListRow(icon: "scalemass.fill", title: "Units",
                               subtitle: "Pounds or kilos",
                               value: profile.units == .metric ? "Metric" : "Imperial") { sheet = .units }
                    NavListRow(icon: "bell.fill", title: "Notifications",
                               subtitle: "Food, evening and streak reminders",
                               value: anyReminderOn ? "On" : "Off") { sheet = .notifications }
                }
            }
            .riseIn(0.05)

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Account")
                ListCard {
                    NavListRow(icon: "crown.fill", title: "Subscription",
                               subtitle: profile.isPremium ? "Omni Premium is active" : "See plans and billing",
                               value: profile.isPremium ? "Active" : nil) { sheet = .subscription }
                    NavListRow(icon: "gift.fill", title: "Earn with Omni",
                               subtitle: "Share Omni and earn Premium time",
                               external: true) {
                        Haptics.tap()
                        openURL(AppConstants.earnURL)
                    }
                    NavListRow(icon: "lock.shield.fill", title: "Privacy & your data",
                               subtitle: "Export, consent, legal and delete") { sheet = .privacyData }
                }
            }
            .riseIn(0.09)

            footer.riseIn(0.13)
        }
        .sheet(item: $sheet) { kind in
            switch kind {
            case .habits: ProfileHabitsSheet()
            case .goals: ProfileGoalsSheet()
            case .privacy: ProfilePrivacySheet()
            case .coach: ProfileCoachSheet()
            case .appearance: ProfileAppearanceSheet()
            case .units: ProfileUnitsSheet()
            case .notifications: ProfileNotificationsSheet()
            case .subscription: ProfileSubscriptionSheet()
            case .privacyData: ProfilePrivacyDataSheet()
            }
        }
        .onAppear {
            ProfileReminders.reschedule(store: store,
                foodOn: remindFood, food: (remindFoodHour, remindFoodMinute),
                eveningOn: remindEvening, evening: (remindEveningHour, remindEveningMinute),
                streakOn: remindStreak, streak: (remindStreakHour, remindStreakMinute))
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            OmniLogo(size: 44)
            Text("Omni \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
                .font(.outfit(13)).foregroundStyle(p.muted)
            Text("Made to keep you going 💜").font(.outfit(12)).foregroundStyle(p.muted)
        }.frame(maxWidth: .infinity).padding(.top, 6)
    }
}

// MARK: - Habits to track

struct ProfileHabitsSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p

    private var availablePresets: [Habit] {
        let taken = Set(data.habits.map { $0.name.lowercased() })
        return HabitPresets.all.filter { !taken.contains($0.name.lowercased()) }
    }

    private func habitSubtitle(_ habit: Habit) -> String {
        var parts = [habit.cadence.label]
        if let amount = habit.amount { parts.append(amount) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        OmniSheet(title: "Habits to track") {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Tracking now", sample: data.isSample)
                if data.habits.isEmpty {
                    FlatCard {
                        EmptyNote(icon: "checklist", text: "No habits yet — add one below to start tracking.")
                    }
                } else {
                    ListCard {
                        ForEach(data.habits) { habit in
                            ListRow(emoji: habit.emoji, title: habit.name, subtitle: habitSubtitle(habit)) {
                                Button(role: .destructive) {
                                    Haptics.warning()
                                    data.removeHabit(habit)
                                    store.showToast("\(habit.name) removed.")
                                } label: {
                                    Text("Remove")
                                        .font(.outfit(13, .semibold))
                                        .foregroundStyle(Color.red)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
                                        .contentShape(.capsule)
                                }
                                .buttonStyle(.bounce)
                                .accessibilityLabel("Remove \(habit.name)")
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Add a habit", sample: data.isSample)
                if availablePresets.isEmpty {
                    FlatCard {
                        EmptyNote(icon: "checkmark.circle.fill", text: "You're already tracking every preset habit.")
                    }
                } else {
                    ListCard {
                        ForEach(availablePresets) { preset in
                            ListRow(emoji: preset.emoji, title: preset.name, subtitle: habitSubtitle(preset)) {
                                Button {
                                    Haptics.success()
                                    data.addHabit(preset)
                                    store.showToast("\(preset.name) added.")
                                } label: {
                                    Text("Add")
                                        .font(.outfit(13, .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(p.primary, in: .capsule)
                                }
                                .buttonStyle(.bounce)
                                .accessibilityLabel("Add \(preset.name)")
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Goals and dates

struct ProfileGoalsSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p

    @State private var showTargets = false
    @State private var showEditStats = false

    private var profile: UserProfile { store.profile }

    var body: some View {
        OmniSheet(title: "Goals and dates") {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Goals by date", sample: data.isSample)
                if data.dateGoals.isEmpty {
                    FlatCard {
                        EmptyNote(icon: "flag.fill", text: "No dated goals yet. Add one from Progress and it will show up here.")
                    }
                } else {
                    ListCard {
                        ForEach(data.dateGoals) { goal in
                            ListRow(emoji: goal.emoji, title: goal.name,
                                    subtitle: "\(goal.date.formatted(.dateTime.month(.abbreviated).day().year())) · Goal \(UnitFormat.weight(goal.targetKg, store.units))") {
                                Button(role: .destructive) {
                                    Haptics.warning()
                                    data.removeDateGoal(goal)
                                    store.showToast("\(goal.name) removed.")
                                } label: {
                                    Text("Remove")
                                        .font(.outfit(13, .semibold))
                                        .foregroundStyle(Color.red)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
                                        .contentShape(.capsule)
                                }
                                .buttonStyle(.bounce)
                                .accessibilityLabel("Remove \(goal.name)")
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Daily targets")
                ListCard {
                    NavListRow(icon: "target", title: "Daily targets",
                               subtitle: "\(Int(profile.targets.calories).formatted()) cal · \(Int(profile.targets.protein))g protein",
                               value: "\(Int(profile.targets.calories).formatted()) cal") { showTargets = true }
                    NavListRow(icon: "person.fill", title: "Edit stats",
                               subtitle: "Goal, weight, height, activity and age") { showEditStats = true }
                    if let tw = profile.targetWeightKg {
                        ListRow(icon: "flag.fill", title: "Target weight",
                                subtitle: "Your goal weight") {
                            Text(UnitFormat.weight(tw, store.units))
                                .font(.outfit(15, .semibold)).foregroundStyle(p.text)
                        }
                    }
                }
                Text("Editing goal, weight, height, activity or age recalculates your daily calories with TargetMath.")
                    .font(.outfit(12)).foregroundStyle(p.muted)
            }
        }
        .sheet(isPresented: $showTargets) { ProfileTargetsSheet() }
        .sheet(isPresented: $showEditStats) { ProfileEditStatsSheet() }
    }
}

// MARK: - Daily targets (moved targets card)

struct ProfileTargetsSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    @State private var calText: String = ""
    @State private var proteinValue: Double = 0
    @State private var calNote: String? = nil
    @State private var targetsLoaded = false

    private var profile: UserProfile { store.profile }

    private func syncTargetEditor() {
        calText = Int(profile.targets.calories.rounded()).formatted()
        proteinValue = profile.targets.protein
        calNote = nil
    }

    private var manualMacrosPreview: Targets {
        let cals = Double(calText.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "")) ?? profile.targets.calories
        let fat = (cals * 0.28 / 9).rounded()
        let carbs = max(0, (cals - proteinValue * 4 - fat * 9) / 4).rounded()
        return Targets(calories: cals, protein: proteinValue, carbs: carbs, fat: fat)
    }

    var body: some View {
        let preview = manualMacrosPreview
        return OmniSheet(title: "Daily targets") {
            FlatCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        TextField("Calories", text: $calText).font(.sora(26, .bold)).foregroundStyle(p.text)
                            .keyboardType(.numberPad).frame(width: 130)
                        Text("cal / day").font(.outfit(14)).foregroundStyle(p.muted)
                        Spacer()
                    }
                    .padding(14).background(p.card, in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Radius.small, style: .continuous).strokeBorder(p.border, lineWidth: 1))
                    if let calNote {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "info.circle.fill").foregroundStyle(p.warning)
                            Text(calNote).font(.outfit(13)).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text("Safe range: \(Int(TargetMath.minCalories(for: profile.sex)).formatted())–6,000 cal. Omni clamps anything outside it and explains why.")
                        .font(.outfit(12)).foregroundStyle(p.muted)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Protein").font(.outfit(14, .medium)).foregroundStyle(p.muted)
                            Spacer()
                            Text("\(Int(proteinValue))g").font(.sora(17, .bold)).foregroundStyle(p.text)
                        }
                        Stepper("Adjust protein", value: $proteinValue, in: 20...300, step: 5).labelsHidden()
                        Slider(value: $proteinValue, in: 20...300, step: 1).tint(p.protein)
                        Text("Macros auto-balance around protein: fat stays at 28% of calories, carbs fill the rest.")
                            .font(.outfit(12)).foregroundStyle(p.muted)
                    }
                    HStack(alignment: .top, spacing: 10) {
                        MacroBar(label: "Protein", eaten: preview.protein, goal: preview.protein, color: p.protein)
                            .overlay(alignment: .topTrailing) { Text("") }
                        MacroBar(label: "Carbs", eaten: preview.carbs, goal: preview.carbs, color: p.carbs)
                        MacroBar(label: "Fat", eaten: preview.fat, goal: preview.fat, color: p.fat)
                    }
                    PrimaryButton(title: "Apply targets", icon: "checkmark") {
                        let raw = Double(calText.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "")) ?? profile.targets.calories
                        let clamped = TargetMath.clampCalories(raw, profile: profile)
                        calText = Int(clamped.value).formatted()
                        calNote = clamped.note
                        var targets = TargetMath.macros(calories: clamped.value, kg: profile.weightKg, goal: TargetMath.compute(profile: profile).effectiveGoal)
                        targets.protein = proteinValue
                        let fat = (clamped.value * 0.28 / 9).rounded()
                        targets.fat = fat
                        targets.carbs = max(0, (clamped.value - proteinValue * 4 - fat * 9) / 4).rounded()
                        targets.calories = clamped.value
                        var prof = store.profile; prof.targets = targets; store.profile = prof
                        Haptics.success()
                        store.showToast(clamped.note ?? "Targets updated.")
                    }
                    SecondaryButton(title: "Reset to recommended", icon: "arrow.counterclockwise") {
                        let rec = TargetMath.compute(profile: profile).targets
                        var prof = store.profile; prof.targets = rec; store.profile = prof
                        syncTargetEditor()
                        Haptics.success(); store.showToast("Recommended targets restored.")
                    }
                }
            }
        }
        .onAppear {
            if !targetsLoaded { syncTargetEditor(); targetsLoaded = true }
        }
        .onChange(of: profile.targets) { _, _ in if targetsLoaded { syncTargetEditor() } }
    }
}

// MARK: - Who sees my activity

struct ProfilePrivacySheet: View {
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p

    var body: some View {
        OmniSheet(title: "Who sees my activity") {
            FlatCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Who can see your activity").font(.sora(17, .bold)).foregroundStyle(p.text)
                    Picker("Who sees my activity", selection: Binding(
                        get: { data.privacy.activity },
                        set: { new in
                            var settings = data.privacy
                            settings.activity = new
                            data.setPrivacy(settings)
                            Haptics.tap()
                        }
                    )) {
                        ForEach(ActivityVisibility.allCases, id: \.self) { visibility in
                            Text(visibility.title).tag(visibility)
                        }
                    }.pickerStyle(.segmented)
                    Text(data.privacy.activity == .friends
                         ? "Friends can see your workouts, runs and check-ins in their activity feed."
                         : "Only you can see your activity. Friends won't see what you log.")
                        .font(.outfit(13)).foregroundStyle(p.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle("Share my goal weight", isOn: Binding(
                        get: { data.privacy.shareGoalWeight },
                        set: { new in
                            var settings = data.privacy
                            settings.shareGoalWeight = new
                            data.setPrivacy(settings)
                            Haptics.tap()
                        }
                    )).font(.outfit(15, .semibold)).foregroundStyle(p.text).tint(p.primary)
                    Text("Off by default. When it's off, your goal weight is never included when you share your progress.")
                        .font(.outfit(12)).foregroundStyle(p.muted)
                }
            }
        }
    }
}

// MARK: - Coach style (moved coach card)

struct ProfileCoachSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @AppStorage("profile.remindFood") private var remindFood = false
    @AppStorage("profile.remindFoodHour") private var remindFoodHour = 12
    @AppStorage("profile.remindFoodMinute") private var remindFoodMinute = 30
    @AppStorage("profile.remindEvening") private var remindEvening = false
    @AppStorage("profile.remindEveningHour") private var remindEveningHour = 20
    @AppStorage("profile.remindEveningMinute") private var remindEveningMinute = 0
    @AppStorage("profile.remindStreak") private var remindStreak = false
    @AppStorage("profile.remindStreakHour") private var remindStreakHour = 19
    @AppStorage("profile.remindStreakMinute") private var remindStreakMinute = 0

    private var profile: UserProfile { store.profile }

    var body: some View {
        OmniSheet(title: "Coach style") {
            Text("Your coach’s voice everywhere — greetings, nudges and celebrations.")
                .font(.outfit(13)).foregroundStyle(p.muted)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(CoachStyle.allCases, id: \.self) { style in
                    let selected = profile.coach == style
                    Button {
                        Haptics.tap()
                        var prof = store.profile; prof.coach = style; store.profile = prof
                        ProfileReminders.reschedule(store: store,
                            foodOn: remindFood, food: (remindFoodHour, remindFoodMinute),
                            eveningOn: remindEvening, evening: (remindEveningHour, remindEveningMinute),
                            streakOn: remindStreak, streak: (remindStreakHour, remindStreakMinute))
                        store.showToast("\(style.emoji) \(style.name) it is.")
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Text(style.emoji).font(.system(size: 24)).frame(width: 46, height: 46)
                                .background(Circle().fill(p.primary.opacity(0.12)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(style.name).font(.outfit(15, .bold)).foregroundStyle(p.text)
                                Text(style.tagline).font(.outfit(12)).foregroundStyle(p.muted)
                                Text("“\(style.sample)”").font(.outfit(13)).italic().foregroundStyle(p.muted)
                            }
                            Spacer()
                            if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(p.primary) }
                        }
                        .padding(12)
                        .background(p.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(selected ? p.primary : p.border, lineWidth: selected ? 2 : 1))
                    }.buttonStyle(.bounce)
                }
            }
        }
    }
}

// MARK: - Appearance (moved preferences: day/night)

struct ProfileAppearanceSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    private var profile: UserProfile { store.profile }

    var body: some View {
        OmniSheet(title: "Appearance") {
            HStack(spacing: 12) {
                appearanceCard(night: false, title: "Day", subtitle: "White + blue")
                appearanceCard(night: true, title: "Night", subtitle: "Black + purple")
            }
            HStack { Text("Or flip anytime with the sun/moon button.").font(.outfit(12)).foregroundStyle(p.muted); Spacer(); ThemeToggle() }
        }
    }

    private func appearanceCard(night: Bool, title: String, subtitle: String) -> some View {
        let selected = profile.isNight == night
        return Button {
            Haptics.medium()
            var prof = store.profile; prof.isNight = night; store.profile = prof
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(night ? Color.black : Color.white)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(night ? p.glow.opacity(0.5) : p.border, lineWidth: 1))
                    VStack(spacing: 5) {
                        Capsule().fill(night ? p.glow : p.primary).frame(width: 52, height: 7)
                        Capsule().fill(night ? p.glow.opacity(0.5) : p.glow).frame(width: 36, height: 7)
                        Capsule().fill(night ? Color(hex: 0x2A2438) : p.border).frame(width: 44, height: 7)
                    }
                }.frame(height: 64)
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.outfit(14, .bold)).foregroundStyle(p.text)
                        Text(subtitle).font(.outfit(11)).foregroundStyle(p.muted)
                    }
                    Spacer()
                    if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(p.primary) }
                }
            }
            .padding(12).background(p.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(selected ? p.primary : p.border, lineWidth: selected ? 2 : 1))
        }.buttonStyle(.bounce)
    }
}

// MARK: - Units (moved preferences: units + water/sleep goals)

struct ProfileUnitsSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    private var profile: UserProfile { store.profile }

    var body: some View {
        OmniSheet(title: "Units") {
            FlatCard {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Units").font(.outfit(14, .semibold)).foregroundStyle(p.text)
                        Picker("Units", selection: Binding(get: { profile.units }, set: { new in
                            var prof = store.profile; prof.units = new; store.profile = prof; Haptics.tap()
                        })) {
                            Text("Imperial (lb)").tag(Units.imperial)
                            Text("Metric (kg)").tag(Units.metric)
                        }.pickerStyle(.segmented)
                    }
                    waterSleepSteppers
                }
            }
        }
    }

    private var waterSleepSteppers: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Water goal", systemImage: "drop.fill").font(.outfit(14, .medium)).foregroundStyle(p.text)
                Spacer()
                Text(UnitFormat.water(profile.waterGoalMl, profile.units)).font(.sora(16, .bold)).foregroundStyle(p.text)
            }
            Stepper("Water goal", value: Binding(
                get: { profile.waterGoalMl },
                set: { v in var prof = store.profile; prof.waterGoalMl = v; store.profile = prof }
            ), in: 500...5000, step: profile.units == .metric ? 100 : 250).labelsHidden().tint(p.water)
            HStack {
                Label("Sleep goal", systemImage: "moon.stars.fill").font(.outfit(14, .medium)).foregroundStyle(p.text)
                Spacer()
                Text("\(profile.sleepGoalHours.formatted(.number.precision(.fractionLength(0...1)))) h").font(.sora(16, .bold)).foregroundStyle(p.text)
            }
            Stepper("Sleep goal", value: Binding(
                get: { profile.sleepGoalHours },
                set: { v in var prof = store.profile; prof.sleepGoalHours = v; store.profile = prof }
            ), in: 4...12, step: 0.5).labelsHidden().tint(p.primary)
        }
    }
}

// MARK: - Notifications (moved reminders card)

struct ProfileNotificationsSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    @AppStorage("profile.remindFood") private var remindFood = false
    @AppStorage("profile.remindFoodHour") private var remindFoodHour = 12
    @AppStorage("profile.remindFoodMinute") private var remindFoodMinute = 30
    @AppStorage("profile.remindEvening") private var remindEvening = false
    @AppStorage("profile.remindEveningHour") private var remindEveningHour = 20
    @AppStorage("profile.remindEveningMinute") private var remindEveningMinute = 0
    @AppStorage("profile.remindStreak") private var remindStreak = false
    @AppStorage("profile.remindStreakHour") private var remindStreakHour = 19
    @AppStorage("profile.remindStreakMinute") private var remindStreakMinute = 0

    private func timeBinding(hour: Binding<Int>, minute: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: hour.wrappedValue, minute: minute.wrappedValue, second: 0, of: .now) ?? .now },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                hour.wrappedValue = c.hour ?? hour.wrappedValue
                minute.wrappedValue = c.minute ?? minute.wrappedValue
            }
        )
    }

    private func reschedule() {
        ProfileReminders.reschedule(store: store,
            foodOn: remindFood, food: (remindFoodHour, remindFoodMinute),
            eveningOn: remindEvening, evening: (remindEveningHour, remindEveningMinute),
            streakOn: remindStreak, streak: (remindStreakHour, remindStreakMinute))
    }

    private func setReminder(_ on: Bool, apply: @escaping () -> Void) {
        if on {
            Task {
                let granted = await ProfileReminders.requestAuthorization()
                if granted { apply(); reschedule() }
                else { store.showToast("Notifications are off — allow them in Settings to use reminders.") }
            }
        } else { apply(); reschedule() }
    }

    // @MainActor reschedule is called from view contexts; wrap via MainActor.assumeIsolated is unnecessary in SwiftUI views (MainActor isolated).

    var body: some View {
        OmniSheet(title: "Notifications") {
            FlatCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Reminders").font(.sora(19, .bold)).foregroundStyle(p.text)
                    Text("Up to three a day, in your coach’s voice. Permission is asked the first time you turn one on.")
                        .font(.outfit(13)).foregroundStyle(p.muted)
                    reminderRow(title: "Food check-in", subtitle: "A midday nudge to log lunch", icon: "fork.knife",
                                on: $remindFood, hour: $remindFoodHour, minute: $remindFoodMinute) { v in setReminder(v) { remindFood = v } }
                    Divider().overlay(p.border)
                    reminderRow(title: "Evening summary", subtitle: "How today landed, at a glance", icon: "moon.zzz.fill",
                                on: $remindEvening, hour: $remindEveningHour, minute: $remindEveningMinute) { v in setReminder(v) { remindEvening = v } }
                    Divider().overlay(p.border)
                    reminderRow(title: "Streak reminder", subtitle: "Only scheduled when nothing is logged yet today", icon: "flame.fill",
                                on: $remindStreak, hour: $remindStreakHour, minute: $remindStreakMinute) { v in setReminder(v) { remindStreak = v } }
                }
            }
        }
        .onAppear { reschedule() }
    }

    private func reminderRow(title: String, subtitle: String, icon: String, on: Binding<Bool>, hour: Binding<Int>, minute: Binding<Int>, apply: @escaping (Bool) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(p.primary).frame(width: 38, height: 38)
                    .background(p.primary.opacity(0.12), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.outfit(15, .semibold)).foregroundStyle(p.text)
                    Text(subtitle).font(.outfit(12)).foregroundStyle(p.muted)
                }
                Spacer()
                Toggle(title, isOn: Binding(get: { on.wrappedValue }, set: { apply($0) })).labelsHidden().tint(p.primary)
            }
            if on.wrappedValue {
                DatePicker(title, selection: timeBinding(hour: hour, minute: minute), displayedComponents: .hourAndMinute)
                    .font(.outfit(14)).foregroundStyle(p.text)
                    .onChange(of: hour.wrappedValue) { _, _ in reschedule() }
                    .onChange(of: minute.wrappedValue) { _, _ in reschedule() }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Subscription (moved billing card)

struct ProfileSubscriptionSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    private var profile: UserProfile { store.profile }

    var body: some View {
        OmniSheet(title: "Subscription") {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Plan & billing")
                ListCard {
                    if profile.isPremium {
                        ListRow(icon: "crown.fill", title: "Omni Premium is active", subtitle: "On this device") {
                            PremiumBadge()
                        }
                    }
                    NavListRow(icon: "crown.fill", title: "Omni Premium",
                               subtitle: profile.isPremium ? "Your premium plan" : "Unlock everything",
                               value: profile.isPremium ? "Active" : "See plans") {
                        store.showPaywall = true
                    }
                    NavListRow(icon: "arrow.counterclockwise", title: "Restore purchases") {
                        store.showToast("Purchases arrive in the next update.")
                    }
                    NavListRow(icon: "ticket.fill", title: "Redeem access code") {
                        store.showToast("Access codes arrive in the next update.")
                    }
                }
            }
        }
    }
}

// MARK: - Privacy & your data (moved privacy card)

struct ProfilePrivacyDataSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(AuthManager.self) private var auth
    @Environment(OmniData.self) private var data
    @Environment(RunTracker.self) private var tracker
    @Environment(\.palette) private var p
    @State private var deleting = false

    @State private var withdrawConfirm = false
    @State private var deleteConfirm = false
    @State private var exportURL: URL? = nil
    @State private var legalPage: ProfileLegalPageKind? = nil

    private func prepareExport() {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let raw = try? enc.encode(store.data) else { return }
        let url = FileManager.default.temporaryDirectory.appending(path: "omni-my-data.json")
        try? raw.write(to: url, options: [.atomic])
        exportURL = url
    }

    var body: some View {
        OmniSheet(title: "Privacy & your data") {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Privacy & your data")
                ListCard {
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            ListRow(icon: "square.and.arrow.up.fill", title: "Download my data") {
                                Image(systemName: "arrow.up.forward.square").font(.system(size: 12)).foregroundStyle(p.muted)
                            }
                        }
                        .buttonStyle(.plain)
                    } else {
                        NavListRow(icon: "square.and.arrow.up.fill", title: "Download my data", value: "Preparing…") { prepareExport() }
                    }
                    NavListRow(icon: "hand.raised.fill", title: "Withdraw consent") { withdrawConfirm = true }
                    NavListRow(icon: "doc.text.fill", title: "Terms of Use") { legalPage = .terms }
                    NavListRow(icon: "lock.shield.fill", title: "Privacy Policy") { legalPage = .privacy }
                    NavListRow(icon: "heart.text.square.fill", title: "Health data policy") { legalPage = .health }
                    HealthWaterSleepRow()
                }
                ListCard {
                    Link(destination: URL(string: "mailto:support@omni.app")!) {
                        ListRow(icon: "envelope.fill", title: "Contact — support@omni.app") {
                            Image(systemName: "arrow.up.forward.square").font(.system(size: 12)).foregroundStyle(p.muted)
                        }
                    }
                    .buttonStyle(.plain)
                    ListRow(icon: "trash.fill", iconTint: .red, title: "Delete account") {
                        Button("Delete") { deleteConfirm = true }
                            .font(.outfit(13, .semibold)).foregroundStyle(Color.red)
                            .buttonStyle(.bounce)
                    }
                }
                Text("Food data from Open Food Facts. Your logs stay on this device; habits, goals and runs are saved to your account when you’re signed in.")
                    .font(.outfit(12)).foregroundStyle(p.muted)
                Text("Omni provides general wellness information, not medical advice. Calorie targets are estimates — talk to a qualified health professional before changing diet, exercise or medication.")
                    .font(.outfit(12)).foregroundStyle(p.muted)
            }
        }
        .sheet(item: $legalPage) { kind in ProfileLegalSheet(kind: kind) }
        .confirmationDialog("Withdraw consent?", isPresented: $withdrawConfirm, titleVisibility: .visible) {
            Button("Withdraw consent", role: .destructive) {
                var prof = store.profile; prof.consent = Consent(); store.profile = prof
                Haptics.warning(); store.showToast("Consent withdrawn. You’ll return to the welcome flow.")
            }
            Button("Keep consent", role: .cancel) {}
        } message: {
            Text("Omni will return to the welcome and consent screens. Your data stays on this device until you delete it.")
        }
        .confirmationDialog("Delete everything?", isPresented: $deleteConfirm, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) {
                Task {
                    if auth.user != nil {
                        deleting = true
                        let ok = await auth.deleteAccount()
                        deleting = false
                        guard ok else {
                            Haptics.warning()
                            store.showToast("Couldn’t delete your account. Check your connection and try again.")
                            return
                        }
                    }
                    ProfileReminders.cancelAll()
                    store.deleteEverything()
                    data.wipeLocalRuns(); tracker.clearSnapshot()
                    Haptics.warning(); store.showToast("Everything deleted.")
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes your profile, food, weight, sleep, workouts and badges from this device. If you’re signed in, it also deletes your account and everything saved to it. This can’t be undone.")
        }
        .onAppear { prepareExport() }
    }
}

// MARK: - Edit stats sheet

struct ProfileEditStatsSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @State private var goal: Goal = .maintain
    @State private var weightText: String = ""
    @State private var heightText: String = ""   // cm (metric) or total inches (imperial)
    @State private var activity: ActivityLevel = .light
    @State private var age: Double = 30

    private var editedKg: Double? {
        guard let v = Double(weightText.replacingOccurrences(of: ",", with: ".")) else { return nil }
        let kg = UnitFormat.kg(from: v, store.units)
        return (kg >= 20 && kg <= 400) ? kg : nil
    }
    private var editedCm: Double? {
        guard let v = Double(heightText.replacingOccurrences(of: ",", with: ".")) else { return nil }
        let cm = store.units == .metric ? v : v * UnitFormat.cmPerInch
        return (cm >= 100 && cm <= 250) ? cm : nil
    }
    private var editedProfile: UserProfile {
        var prof = store.profile
        prof.goal = goal; prof.activity = activity; prof.age = Int(age.rounded())
        if let kg = editedKg { prof.weightKg = kg }
        if let cm = editedCm { prof.heightCm = cm }
        return prof
    }
    private var preview: TargetMath.Result { TargetMath.compute(profile: editedProfile) }
    private var valid: Bool { editedKg != nil && editedCm != nil }

    private var goalTitle: (Goal) -> String { { g in g == .lose ? "Lose weight" : g == .maintain ? "Maintain" : "Build muscle" } }

    var body: some View {
        ProfileSheetShell(title: "Edit stats") {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Goal").font(.outfit(14, .semibold)).foregroundStyle(p.text)
                    HStack(spacing: 8) {
                        ForEach([Goal.lose, .maintain, .gain], id: \.self) { g in
                            Chip(title: goalTitle(g), icon: g.emoji, selected: goal == g) { goal = g }
                        }
                    }
                }
                HStack(spacing: 12) {
                    field(title: "Weight (\(UnitFormat.weightUnit(store.units)))", text: $weightText, keyboard: .decimalPad)
                    field(title: store.units == .metric ? "Height (cm)" : "Height (total inches)", text: $heightText, keyboard: .decimalPad)
                }
                if store.units == .imperial, let cm = editedCm {
                    Text("That’s \(UnitFormat.height(cm, .imperial)) tall.").font(.outfit(12)).foregroundStyle(p.muted)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Age").font(.outfit(14, .semibold)).foregroundStyle(p.text)
                        Spacer(); Text("\(Int(age))").font(.sora(17, .bold)).foregroundStyle(p.text)
                    }
                    Slider(value: $age, in: 13...100, step: 1).tint(p.primary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Activity").font(.outfit(14, .semibold)).foregroundStyle(p.text)
                    Picker("Activity", selection: $activity) {
                        ForEach(ActivityLevel.allCases, id: \.self) { a in
                            Text("\(a.emoji) \(a.title)").tag(a)
                        }
                    }.pickerStyle(.menu).tint(p.text)
                    Text(activity.hint).font(.outfit(12)).foregroundStyle(p.muted)
                }
                FlatCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("New daily calories").font(.outfit(13, .semibold)).foregroundStyle(p.muted)
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(Int(store.profile.targets.calories).formatted())").font(.sora(20, .bold)).foregroundStyle(p.muted)
                            Image(systemName: "arrow.right").foregroundStyle(p.primary)
                            Text("\(Int(preview.targets.calories).formatted()) cal").font(.sora(26, .heavy)).foregroundStyle(p.text)
                        }
                        Text("Protein \(Int(preview.targets.protein))g · Carbs \(Int(preview.targets.carbs))g · Fat \(Int(preview.targets.fat))g")
                            .font(.outfit(13)).foregroundStyle(p.muted)
                        if let reason = preview.loseBlockedReason {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.warning)
                                Text(reason).font(.outfit(13)).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
                            }
                        } else if preview.effectiveGoal != goal {
                            Text("Omni applied \(preview.effectiveGoal.title) instead of your chosen goal.").font(.outfit(13)).foregroundStyle(p.muted)
                        }
                    }
                }
                PrimaryButton(title: "Save changes", icon: "checkmark", disabled: !valid) {
                    var prof = editedProfile
                    prof.targets = preview.targets
                    store.profile = prof
                    Haptics.success(); store.showToast("Stats saved — targets updated to \(Int(preview.targets.calories).formatted()) cal.")
                    dismiss()
                }
                SecondaryButton(title: "Cancel") { dismiss() }
                Spacer()
            }
        }
        .onAppear {
            goal = store.profile.goal; activity = store.profile.activity; age = Double(store.profile.age)
            weightText = UnitFormat.weightValue(store.profile.weightKg, store.units).formatted(.number.precision(.fractionLength(0...1)))
            heightText = store.units == .metric
                ? Int(store.profile.heightCm.rounded()).description
                : Int((store.profile.heightCm / UnitFormat.cmPerInch).rounded()).description
        }
    }

    private func field(title: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.outfit(13, .semibold)).foregroundStyle(p.muted)
            TextField("0", text: text).font(.sora(22, .bold)).foregroundStyle(p.text)
                .keyboardType(keyboard).padding(14)
                .background(p.card, in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.small, style: .continuous).strokeBorder(p.border, lineWidth: 1))
        }.frame(maxWidth: .infinity)
    }
}

// MARK: - Legal pages

enum ProfileLegalPageKind: String, Identifiable, CaseIterable {
    case terms, privacy, health
    var id: String { rawValue }
    var title: String {
        switch self {
        case .terms: return "Terms of Use"
        case .privacy: return "Privacy Policy"
        case .health: return "Health data policy"
        }
    }
}

struct ProfileLegalSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let kind: ProfileLegalPageKind
    var body: some View {
        NavigationStack {
            ProfileLegalPage(kind: kind)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .environment(store).environment(\.palette, store.palette)
    }
}

struct ProfileLegalPage: View {
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    let kind: ProfileLegalPageKind

    private var sections: [(String, String)] {
        switch kind {
        case .terms:
            return [
                ("Welcome to Omni", "Omni is a fitness and nutrition tracker. By using Omni you agree to these Terms. If you don’t agree, please don’t use the app."),
                ("Your account & data", "Your profile and logs are stored on your own device. You are responsible for keeping your device secure and for the accuracy of what you log."),
                ("Health disclaimer", "Omni provides general wellness information, not medical advice, diagnosis or treatment. Calorie targets are estimates. Talk to a qualified health professional before changing diet, exercise or medication — especially if you are pregnant, have a medical condition, or have a history of eating disorders."),
                ("Premium", "Optional Premium features are described in-app. Subscriptions, pricing and billing are handled through the store and become available when subscriptions launch; see Plan & billing in Profile."),
                ("Acceptable use", "Don’t misuse Omni, attempt to disrupt the service, or use another person’s data. We may limit features that are abused."),
                ("Changes & contact", "We may update these Terms and will note material changes in-app. Questions: support@omni.app."),
                ("Food data", "Food data from Open Food Facts (Open Database License). Nutritional values may vary by brand and preparation."),
            ]
        case .privacy:
            return [
                ("What stays on your device", "Your profile, food, water, weight, sleep and workout logs are stored on this device. Omni does not sell your personal data."),
                ("What you choose to share", "If you export your data (Download my data) or contact support, that copy is under your control. Contact emails go to support@omni.app."),
                ("Notifications", "Reminder settings are stored on-device. If you enable reminders, Omni asks iOS for notification permission and schedules local notifications — no reminder content leaves your device."),
                ("Third parties", "Food lookups may use Open Food Facts when you search foods. AI coach features, when used, only receive what is needed for your request."),
                ("Your controls", "Export, withdraw consent, or delete everything at any time from Profile → Privacy & your data. Deleting removes your on-device data permanently."),
                ("Contact", "Privacy questions: support@omni.app."),
            ]
        case .health:
            return [
                ("Why Omni asks about health", "Omni asks whether you are pregnant, have a medical condition, or have a history of eating disorders so it can keep calorie targets safe — for example holding weight-loss goals at maintenance when caution applies."),
                ("How it’s used", "Health answers are stored on your device with your profile and only used to adjust targets and safety messaging. They are not sold or used for advertising."),
                ("Your choices", "You can answer “Prefer not to say”, withdraw consent, or delete everything from Profile at any time. Withdrawing consent returns you to the welcome flow."),
                ("Not medical advice", "Omni’s targets and coaching are general wellness estimates, not medical advice. Please work with a qualified professional for personalised guidance."),
                ("Food data", "Food data from Open Food Facts. Values are estimates and can vary."),
            ]
        }
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(kind.title).font(.sora(28, .heavy)).foregroundStyle(p.text)
                    Text("Version \(Consent.currentTerms) · Effective 1 December 2026").font(.outfit(13)).foregroundStyle(p.muted)
                    ForEach(Array(sections.enumerated()), id: \.offset) { _, pair in
                        FlatCard {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(pair.0).font(.sora(16, .bold)).foregroundStyle(p.text)
                                Text(pair.1).font(.outfit(14)).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    Spacer(minLength: 8)
                }.padding(20)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .foregroundStyle(p.muted)
                }
            }
        }
    }
}
