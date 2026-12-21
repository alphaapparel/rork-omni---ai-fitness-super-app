import SwiftUI

// MARK: - Shared date switcher (used by the Log tab)

struct HomeDateSwitcher: View {
    @Environment(\.palette) private var p
    @Binding var dayKey: String

    private var isToday: Bool { dayKey == DayKey.today }

    private var label: String {
        if isToday { return "Today" }
        guard let date = DayKey.date(dayKey) else { return dayKey }
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        if Calendar.current.isDate(date, inSameDayAs: yesterday) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func shift(_ days: Int) {
        guard let date = DayKey.date(dayKey),
              let next = Calendar.current.date(byAdding: .day, value: days, to: date) else { return }
        let key = DayKey.key(next)
        guard key <= DayKey.today else { return }
        Haptics.tap()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { dayKey = key }
    }

    var body: some View {
        HStack(spacing: 8) {
            navButton(system: "chevron.left") { shift(-1) }
            Button { Haptics.tap(); withAnimation { dayKey = DayKey.today } } label: {
                HStack(spacing: 6) {
                    Text(label).font(.sora(15, .semibold)).foregroundStyle(p.text)
                    if !isToday {
                        Text("Today").font(.outfit(12, .semibold)).foregroundStyle(p.accentText)
                    }
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .lineLimit(1)
                .background(p.card, in: .capsule)
            }
            .buttonStyle(.bounce)
            .accessibilityLabel("Jump to today")
            navButton(system: "chevron.right", disabled: isToday) { shift(1) }
        }
    }

    private func navButton(system: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(disabled ? p.muted.opacity(0.4) : p.text)
                .frame(width: 44, height: 44)
                .background(p.card, in: .circle)
        }
        .buttonStyle(.bounce)
        .opacity(disabled ? 0.5 : 1)
        .disabled(disabled)
        .accessibilityLabel(system == "chevron.left" ? "Previous day" : "Next day")
    }
}

// MARK: - Home

enum HomeTab: String, PillTabItem {
    case meals, habits, coach
    var title: String {
        switch self {
        case .meals: "Meals"
        case .habits: "Habits"
        case .coach: "Coach"
        }
    }
}

struct HomeView: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p

    @RememberedTab("home") private var tab: HomeTab = .meals
    @State private var showScore = false

    // Coach tip (AI, cached per day)
    @State private var tipLoading = false
    @State private var tipError = false
    @State private var tipLoadedForDay: String?

    private let day = DayKey.today
    private var totals: OmniStore.Totals { store.totals(on: day) }
    private var targets: Targets { store.profile.targets }
    private var caloriesLeft: Double { targets.calories - totals.calories }
    private var coachTip: String? { store.data.coachTips[day] }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: .now)
        let part = h < 12 ? "Good morning" : (h < 18 ? "Good afternoon" : "Good evening")
        let n = store.profile.name.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? ""
        return n.isEmpty ? part : "\(part), \(n)"
    }

    var body: some View {
        let score = data.score(day: day, store: store)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                header(score: score.total).riseIn(0)
                ringCard.riseIn(0.05)
                PrimaryButton(title: "Log food", icon: "plus") { store.openLog(nil) }
                WaterCard()
                    .riseIn(0.1)
                VStack(alignment: .leading, spacing: 16) {
                    PillTabs(selection: $tab) { item in
                        item == .habits && !data.habits.isEmpty ? "\(data.doneCount())/\(data.habits.count)" : nil
                    }
                    Group {
                        switch tab {
                        case .meals: mealsTab
                        case .habits: habitsTab
                        case .coach: coachTab
                        }
                    }
                    .transition(.opacity)
                }
                .riseIn(0.15)
            }
            .padding(.horizontal, Space.screen)
            .padding(.top, 12)
            .padding(.bottom, Space.tabBarClearance)
        }
        .scrollIndicators(.hidden)
        .animation(.easeInOut(duration: 0.2), value: tab)
        .task { await loadCoachTipIfNeeded() }
        .sheet(isPresented: $showScore) {
            ScoreSheet()
                .environment(store)
                .environment(data)
                .environment(\.palette, store.palette)
        }
    }

    // MARK: Header

    private func header(score: Int) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting)
                    .font(.sora(26, .bold))
                    .tracking(-0.8)
                    .foregroundStyle(p.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.outfit(15))
                    .foregroundStyle(p.muted)
            }
            Spacer(minLength: 8)
            Button {
                Haptics.tap(); showScore = true
            } label: {
                HStack(spacing: 6) {
                    Text("Score").font(.outfit(14, .medium)).foregroundStyle(p.muted)
                    Text("\(score)").font(.sora(16, .bold)).foregroundStyle(p.text).monospacedDigit()
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(p.card, in: .capsule)
            }
            .buttonStyle(.bounce)
            .accessibilityLabel("Score \(score). Open breakdown")
        }
    }

    // MARK: Calorie ring

    private var ringCard: some View {
        FlatCard {
            VStack(spacing: 20) {
                ProgressRing(progress: targets.calories > 0 ? totals.calories / targets.calories : 0, lineWidth: 16) {
                    VStack(spacing: 2) {
                        Text(caloriesLeft < 0 ? (-caloriesLeft).cal : caloriesLeft.cal)
                            .font(.sora(40, .bold))
                            .tracking(-1)
                            .foregroundStyle(caloriesLeft < 0 ? p.warning : p.text)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        Text(caloriesLeft < 0 ? "calories over" : "calories left")
                            .font(.outfit(14, .medium))
                            .foregroundStyle(caloriesLeft < 0 ? p.warning : p.muted)
                    }
                    .padding(.horizontal, 22)
                }
                .frame(width: 180, height: 180)

                HStack(spacing: 0) {
                    macro("Protein", totals.protein, targets.protein, p.protein)
                    macro("Carbs", totals.carbs, targets.carbs, p.carbs)
                    macro("Fat", totals.fat, targets.fat, p.fat)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func macro(_ label: String, _ eaten: Double, _ goal: Double, _ color: Color) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(eaten.g).font(.sora(18, .bold)).foregroundStyle(p.text).monospacedDigit()
                Text("/ \(goal.g)").font(.outfit(13)).foregroundStyle(p.muted).monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(label).font(.outfit(13, .medium)).foregroundStyle(p.muted)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Meals tab

    private var mealsTab: some View {
        ListCard {
            ForEach(MealType.allCases) { meal in
                mealRow(meal)
            }
        }
    }

    @ViewBuilder private func mealRow(_ meal: MealType) -> some View {
        let entries = store.foods(on: day).filter { $0.meal == meal }
        if entries.isEmpty {
            let usual = store.usualFoods(for: meal, limit: 3)
            ListRow(emoji: meal.emoji, title: meal.title,
                    subtitle: usual.isEmpty ? "Not logged yet" : "Your usual: \(usual.map(\.name).joined(separator: ", "))") {
                Button {
                    if usual.isEmpty {
                        store.openLog(nil, meal: meal)
                    } else {
                        store.logFoods(usual, meal: meal, day: day, source: .saved)
                        let kcal = usual.reduce(0) { $0 + $1.calories }
                        store.showToast("\(meal.title) logged · \(kcal.cal) cal")
                    }
                } label: {
                    Text("Add")
                        .font(.outfit(14, .semibold))
                        .foregroundStyle(p.text)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
                        .contentShape(.capsule)
                }
                .buttonStyle(.bounce)
                .accessibilityLabel(usual.isEmpty ? "Add \(meal.title)" : "Add your usual \(meal.title.lowercased())")
            }
        } else {
            let kcal = entries.reduce(0) { $0 + $1.item.calories }
            Button {
                Haptics.tap(); store.tab = .log
            } label: {
                ListRow(emoji: meal.emoji, title: meal.title,
                        subtitle: entries.map(\.item.name).joined(separator: ", ")) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(kcal.cal).font(.sora(15, .bold)).foregroundStyle(p.text).monospacedDigit()
                        Text("cal").font(.outfit(12)).foregroundStyle(p.muted)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Habits tab

    @ViewBuilder private var habitsTab: some View {
        if data.habits.isEmpty {
            FlatCard {
                VStack(alignment: .leading, spacing: 16) {
                    EmptyNote(icon: "checklist", text: "Pick a few habits to track — water, creatine, stretching, sauna and more.")
                    SecondaryButton(title: "Choose habits", icon: "plus") { store.tab = .profile }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if data.isSample {
                    HStack { SampleTag(); Spacer() }
                }
                ListCard {
                    ForEach(data.habits) { habit in
                        let done = data.isDone(habit)
                        Button {
                            if done { Haptics.tap() } else { Haptics.success() }
                            data.toggle(habit)
                        } label: {
                            ListRow(emoji: habit.emoji, title: habit.name, subtitle: habitSubtitle(habit)) {
                                RoundCheck(checked: done)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(habit.name), \(done ? "done" : "not done")")
                        .accessibilityAddTraits(.isButton)
                    }
                }
            }
        }
    }

    private func habitSubtitle(_ h: Habit) -> String {
        var bits: [String] = []
        if let a = h.amount { bits.append(a) }
        switch h.cadence {
        case .daily:
            let s = data.streak(for: h)
            if s > 0 { bits.append("\(s)-day streak") }
        case .weekly(let times):
            bits.append("\(data.timesThisWeek(h))/\(times) this week")
        }
        return bits.joined(separator: " · ")
    }

    // MARK: Coach tab

    private var nudge: CoachNudge {
        let input = data.scoreInput(day: day, store: store)
        if !input.anyFoodLogged {
            return CoachNudge(text: "Nothing logged yet today.", actionTitle: "Log food", action: .logFood)
        }
        if input.trainingPlanned && !input.trained {
            return CoachNudge(text: "Today's workout is waiting.", actionTitle: "Start workout", action: .startWorkout)
        }
        let lastWeigh = store.data.weights.last?.date ?? .distantPast
        if Date.now.timeIntervalSince(lastWeigh) > 7 * 86_400 {
            return CoachNudge(text: "It's been a while since your last weigh-in.", actionTitle: "Log weight", action: .logWeight)
        }
        if input.habitsTotal > input.habitsDone {
            return CoachNudge(text: "\(input.habitsTotal - input.habitsDone) habits left today.", actionTitle: "Open habits", action: .openHabits)
        }
        return CoachNudge(text: "You're on track today.", actionTitle: "Log food", action: .logFood)
    }

    private func run(_ action: CoachAction) {
        switch action {
        case .logFood: store.openLog(nil)
        case .logWeight: store.tab = .progress
        case .startWorkout: store.tab = .train
        case .openHabits: withAnimation { tab = .habits }
        }
    }

    private var coachTab: some View {
        let n = nudge
        return FlatCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Text(store.profile.coach.emoji).font(.system(size: 20))
                        .frame(width: 38, height: 38)
                        .background(p.text.opacity(0.05), in: .circle)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.profile.coach.name).font(.outfit(16, .semibold)).foregroundStyle(p.text)
                        Text(n.text).font(.outfit(13)).foregroundStyle(p.muted).lineLimit(2)
                    }
                    Spacer()
                }

                if tipLoading && coachTip == nil {
                    HomeShimmerLines()
                } else if tipError && coachTip == nil {
                    HStack {
                        Text("Your tip couldn't load just now.").font(.outfit(14)).foregroundStyle(p.muted)
                        Spacer()
                        Button("Try again") { Task { await generateCoachTip(force: true) } }
                            .font(.outfit(14, .semibold)).foregroundStyle(p.accentText)
                            .buttonStyle(.bounce)
                    }
                } else if let coachTip {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(coachTip)
                            .font(.outfit(16))
                            .foregroundStyle(p.text)
                            .fixedSize(horizontal: false, vertical: true)
                        AILabel()
                    }
                }

                PrimaryButton(title: n.actionTitle) { run(n.action) }
                SecondaryButton(title: "Ask coach", icon: "bubble.left.and.text.bubble.right") {
                    store.showToast("Coach chat arrives in the next update")
                }
            }
        }
    }

    private func loadCoachTipIfNeeded() async {
        guard coachTip == nil, tipLoadedForDay != DayKey.today else { return }
        await generateCoachTip()
    }

    private func generateCoachTip(force: Bool = false) async {
        if !force, coachTip != nil { return }
        tipLoading = true
        tipError = false
        let today = DayKey.today
        let foods = store.foods(on: today)
        let list = foods.map { "\($0.item.name) (\($0.item.calories.cal) cal, P \($0.item.protein.g) C \($0.item.carbs.g) F \($0.item.fat.g))" }.joined(separator: "; ")
        let prompt = """
        \(store.aiUserContext)
        Foods logged today: \(list.isEmpty ? "nothing yet" : list).
        Give ONE short, practical tip for the rest of today based on what was eaten (e.g. protein, water, balance). 2 sentences max, no greeting.
        """
        do {
            let text = try await AIClient.text(system: store.profile.coach.voice, user: prompt)
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { throw ProxyError.noData }
            store.data.coachTips[today] = trimmed
            tipError = false
        } catch {
            tipError = true
        }
        tipLoadedForDay = today
        tipLoading = false
    }
}

// MARK: - Shimmer lines

struct HomeShimmerLines: View {
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<3, id: \.self) { i in
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(p.primary.opacity(phase ? 0.10 : 0.22))
                    .frame(height: 13)
                    .frame(maxWidth: i == 2 ? 180 : .infinity, alignment: .leading)
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { phase.toggle() }
        }
    }
}

// MARK: - Water goal sheet

struct HomeWaterGoalSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var goalMl: Double = 2000

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                VStack(spacing: 20) {
                    Text("How much water do you want each day?")
                        .font(.outfit(15)).foregroundStyle(p.muted)
                        .multilineTextAlignment(.center)
                    Text(UnitFormat.water(goalMl, store.units))
                        .font(.sora(40, .heavy)).foregroundStyle(p.text)
                    Stepper(value: $goalMl, in: 500...4000, step: 250) {
                        Text("Daily goal").font(.outfit(15, .medium)).foregroundStyle(p.text)
                    }
                    .tint(p.primary)
                    .padding(18)
                    .background(p.card, in: .rect(cornerRadius: Radius.card, style: .continuous))
                    if let note = clampNote {
                        Text(note).font(.outfit(13)).foregroundStyle(p.warning)
                    }
                    PrimaryButton(title: "Save goal", icon: "checkmark") {
                        store.profile.waterGoalMl = goalMl
                        Haptics.success()
                        dismiss()
                    }
                    Spacer()
                }
                .padding(20)
            }
            .navigationTitle("Water goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(.outfit(15, .semibold)).foregroundStyle(p.primary)
                }
            }
        }
        .onAppear { goalMl = store.profile.waterGoalMl }
    }

    private var clampNote: String? {
        // Soft guidance only; any value in range is allowed.
        goalMl < 1000 ? "That's on the low side — most people feel best around 2L." : nil
    }
}
