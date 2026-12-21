import SwiftUI

// MARK: - Sheet shell (used by the log-weight / target / badge sheets below)

struct ProgressSheetShell<Content: View>: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text(title).font(.sora(26, .heavy)).foregroundStyle(p.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                                .foregroundStyle(p.muted).frame(width: 38, height: 38)
                                .background(p.card, in: .circle)
                        }.buttonStyle(.bounce).accessibilityLabel("Close")
                    }
                    content
                    Spacer(minLength: 12)
                }.padding(20)
            }
        }
        .environment(store).environment(\.palette, store.palette)
    }
}

private func progressShortDate(_ key: String) -> String {
    guard let d = DayKey.date(key) else { return key }
    return d.formatted(.dateTime.month(.abbreviated).day())
}

private func progressFullDate(_ date: Date) -> String {
    date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
}

// MARK: - Tabs

enum ProgressTab: String, PillTabItem {
    case weight, photos, score, habits
    var title: String {
        switch self {
        case .weight: "Weight"
        case .photos: "Photos"
        case .score: "Score"
        case .habits: "Habits"
        }
    }
}

// MARK: - Main

struct ProgressTabView: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p
    @RememberedTab("progress") private var tab: ProgressTab = .weight
    @State private var showLogWeight = false
    @State private var showTarget = false
    @State private var showAddDateGoal = false

    var body: some View {
        MainScreen {
            LargeTitle(title: "Progress")
        } tabs: {
            PillTabs(selection: $tab)
        } content: {
            switch tab {
            case .weight: weightTab.riseIn(0)
            case .photos: photosTab.riseIn(0)
            case .score: scoreTab.riseIn(0)
            case .habits: habitsTab.riseIn(0)
            }
        }
        .sheet(isPresented: $showLogWeight) { ProgressLogWeightSheet() }
        .sheet(isPresented: $showTarget) { ProgressTargetWeightSheet() }
        .sheet(isPresented: $showAddDateGoal) { ProgressAddDateGoalSheet() }
    }

    // MARK: Weight

    private var weightHistory: (entries: [WeightEntry], isSample: Bool) {
        let h = data.weightHistory(real: store.data.weights)
        return (h.entries.sorted { $0.date < $1.date }, h.isSample)
    }

    private var currentKg: Double {
        weightHistory.entries.last?.kg ?? store.profile.weightKg
    }

    private var trend: GoalProjection.Trend? {
        GoalProjection.trend(weightHistory.entries)
    }

    private var projectedDate: Date? {
        guard let trend, let target = store.profile.targetWeightKg else { return nil }
        return GoalProjection.projectedDate(trend: trend, targetKg: target)
    }

    private var weightChangeText: String? {
        let entries = weightHistory.entries
        guard entries.count >= 2, let first = entries.first, let last = entries.last else { return nil }
        let deltaKg = last.kg - first.kg
        let shown = UnitFormat.weightValue(deltaKg, store.units)
        let sign = shown > 0 ? "+" : shown < 0 ? "−" : ""
        let amount = abs(shown).formatted(.number.precision(.fractionLength(0...1)))
        return "\(sign)\(amount) \(UnitFormat.weightUnit(store.units)) since \(progressShortDate(first.day))"
    }

    private var goalLine: some View {
        Group {
            if store.profile.targetWeightKg == nil {
                Button {
                    Haptics.tap(); showTarget = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "target").font(.system(size: 13, weight: .semibold))
                        Text("No target set").font(.outfit(14, .semibold))
                    }.foregroundStyle(p.accentText)
                    .padding(.vertical, 14).padding(.horizontal, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.bounce)
                .accessibilityLabel("Set a target weight")
            } else if trend == nil {
                Text("Not enough data yet — log 3 weigh-ins over 2 weeks")
                    .font(.outfit(14)).foregroundStyle(p.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let projectedDate, let target = store.profile.targetWeightKg {
                Text("On pace for \(UnitFormat.weight(target, store.units)) by \(progressFullDate(projectedDate))")
                    .font(.outfit(14, .medium)).foregroundStyle(p.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let target = store.profile.targetWeightKg {
                Text("At this pace, \(UnitFormat.weight(target, store.units)) is out of reach — the trend is heading the other way.")
                    .font(.outfit(14)).foregroundStyle(p.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var weightTab: some View {
        let hist = weightHistory
        return VStack(alignment: .leading, spacing: Space.section) {
            FlatCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Text("Weight").font(.sora(17, .semibold)).foregroundStyle(p.text)
                        if hist.isSample { SampleTag() }
                        Spacer()
                        if let target = store.profile.targetWeightKg {
                            Button { showTarget = true } label: {
                                Text("Goal \(UnitFormat.weight(target, store.units))")
                                    .font(.outfit(13, .semibold)).foregroundStyle(p.accentText)
                                    .lineLimit(1)
                            }.buttonStyle(.bounce)
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(UnitFormat.weight(currentKg, store.units))
                            .font(.sora(38, .bold)).foregroundStyle(p.text)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        if let t = weightChangeText {
                            Text(t).font(.outfit(14, .medium)).foregroundStyle(p.muted)
                                .lineLimit(2)
                        }
                    }
                    goalLine
                    if hist.entries.isEmpty {
                        EmptyNote(icon: "scalemass.fill", text: "No weigh-ins yet. Log today’s weight to start your trend.")
                    } else {
                        ProgressWeightChart(entries: hist.entries, trend: trend,
                                            targetKg: store.profile.targetWeightKg,
                                            projectedDate: projectedDate, units: store.units)
                        HStack(spacing: 16) {
                            legend(color: p.primary, label: "Weigh-ins")
                            if projectedDate != nil {
                                HStack(spacing: 6) {
                                    Capsule().fill(p.accentText).frame(width: 18, height: 3)
                                    Text("Projection").font(.outfit(12)).foregroundStyle(p.muted)
                                }
                            }
                            if store.profile.targetWeightKg != nil { legend(color: p.success, label: "Target") }
                        }
                    }
                }
            }

            PrimaryButton(title: "Log weight", icon: "plus") { showLogWeight = true }

            dateGoalsSection
        }
    }

    private func legend(color: Color, label: String) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 18, height: 4)
            Text(label).font(.outfit(12)).foregroundStyle(p.muted)
        }
    }

    // MARK: Date goals

    private var dateGoalsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionLabel(title: "Date goals", sample: data.isSample)
            if data.dateGoals.isEmpty {
                FlatCard {
                    EmptyNote(icon: "calendar", text: "No date goals yet. Add one — a trip, a wedding, race day — and Omni works out the pace.")
                }
            } else {
                ForEach(data.dateGoals) { goal in
                    dateGoalCard(goal)
                }
            }
            SecondaryButton(title: "Add date goal", icon: "plus") { showAddDateGoal = true }
        }
    }

    private func dateGoalCard(_ goal: DateGoal) -> some View {
        let tdee = TargetMath.compute(profile: store.profile).tdee
        let plan = GoalProjection.plan(goal: goal, currentKg: trend?.currentKg ?? currentKg,
                                       tdee: tdee, sex: store.profile.sex, trend: trend)
        return FlatCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Text(goal.emoji.isEmpty ? "🎯" : goal.emoji).font(.system(size: 20))
                        .frame(width: 38, height: 38)
                        .background(p.text.opacity(0.05), in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(goal.name).font(.outfit(16, .semibold)).foregroundStyle(p.text).lineLimit(1)
                        Text("\(progressFullDate(goal.date)) · \(plan.daysLeft) day\(plan.daysLeft == 1 ? "" : "s") left")
                            .font(.outfit(13)).foregroundStyle(p.muted).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Menu {
                        Button(role: .destructive) {
                            Haptics.warning()
                            data.removeDateGoal(goal)
                            store.showToast("Date goal removed.")
                        } label: { Label("Remove goal", systemImage: "trash") }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 17)).foregroundStyle(p.muted)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Goal options")
                }
                HStack(spacing: 12) {
                    StatColumn(value: UnitFormat.weight(goal.targetKg, store.units), label: "Target")
                    StatColumn(value: "\(Int(plan.dailyCalories.rounded()).formatted())", label: "Cal / day")
                    if let onPace = plan.onPaceKg {
                        StatColumn(value: UnitFormat.weight(onPace, store.units), label: "On pace")
                    }
                }
                if plan.unsafe {
                    Text(plan.saferDate.map { "Too fast to be safe — try \(progressFullDate($0))" } ?? "Too fast to be safe — try a later date")
                        .font(.outfit(14, .medium)).foregroundStyle(p.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .contextMenu {
            Button(role: .destructive) {
                data.removeDateGoal(goal)
                store.showToast("Date goal removed.")
            } label: { Label("Remove goal", systemImage: "trash") }
        }
    }

    // MARK: Photos

    private var photosTab: some View {
        let sorted = data.checkIns.sorted { $0.date < $1.date }
        let latestTwo = Array(sorted.suffix(2))
        return VStack(alignment: .leading, spacing: Space.section) {
            SectionLabel(title: "Compare", sample: data.isSample)
            if latestTwo.isEmpty {
                FlatCard {
                    EmptyNote(icon: "photo.on.rectangle", text: "No check-ins yet. Your first two photos will sit side by side here so you can see the change.")
                }
            } else {
                HStack(spacing: 12) {
                    ForEach(latestTwo) { ci in
                        photoTile(ci)
                    }
                    if latestTwo.count == 1 {
                        VStack(spacing: 8) {
                            Image(systemName: "photo.on.rectangle").font(.system(size: 22)).foregroundStyle(p.muted)
                            Text("No earlier check-in yet").font(.outfit(12)).foregroundStyle(p.muted)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 190)
                        .background(p.text.opacity(0.05), in: .rect(cornerRadius: Radius.card, style: .continuous))
                    }
                }
            }

            if let latest = sorted.last, let read = latest.read {
                VStack(alignment: .leading, spacing: 16) {
                    SectionLabel(title: "AI read", sample: data.isSample)
                    FlatCard {
                        VStack(alignment: .leading, spacing: 16) {
                            readSection(title: "What's changed", text: read.changes)
                            if !read.developed.isEmpty {
                                readBullets(title: "Developed", items: read.developed)
                            }
                            if !read.lagging.isEmpty {
                                readBullets(title: "Lagging", items: read.lagging)
                            }
                            readSection(title: "Posture", text: read.posture)
                            if !read.suggestions.isEmpty {
                                readBullets(title: "Suggestions", items: read.suggestions)
                            }
                            AILabel()
                        }
                    }
                }
            } else if !latestTwo.isEmpty {
                FlatCard {
                    EmptyNote(icon: "sparkles", text: "No AI read for your latest check-in yet.")
                }
            }

            PrimaryButton(title: "New check-in", icon: "camera") {
                store.showToast("Photo check-ins arrive in the next update")
            }
        }
    }

    private func photoTile(_ ci: PhysiqueCheckIn) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "photo.on.rectangle").font(.system(size: 26)).foregroundStyle(p.muted)
            Text(progressFullDate(ci.date))
                .font(.outfit(12, .medium)).foregroundStyle(p.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 190)
        .background(p.text.opacity(0.05), in: .rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityLabel("Check-in photo from \(progressFullDate(ci.date))")
    }

    private func readSection(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.outfit(14, .semibold)).foregroundStyle(p.text)
            Text(text).font(.outfit(14)).foregroundStyle(p.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func readBullets(title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.outfit(14, .semibold)).foregroundStyle(p.text)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Text("•").font(.outfit(14)).foregroundStyle(p.accentText)
                    Text(item).font(.outfit(14)).foregroundStyle(p.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Score

    private var scoreTab: some View {
        let today = data.score(day: DayKey.today, store: store)
        return VStack(alignment: .leading, spacing: Space.section) {
            FlatCard {
                VStack(spacing: 6) {
                    Text("\(today.total)")
                        .font(.sora(64, .bold)).tracking(-2)
                        .foregroundStyle(p.text).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(ScoreCopy.label(today.total))
                        .font(.outfit(15, .medium)).foregroundStyle(p.muted)
                }
                .frame(maxWidth: .infinity)
            }
            FlatCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Last 7 days").font(.sora(17, .semibold)).foregroundStyle(p.text)
                    ProgressScoreWeekChart(week: data.scoreWeek(store: store))
                }
            }
            VStack(alignment: .leading, spacing: 16) {
                SectionLabel(title: "Breakdown")
                ScoreBreakdownCard(score: today)
            }
        }
    }

    // MARK: Habits

    private var habitsTab: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            SectionLabel(title: "Habits", sample: data.isSample)
            if data.habits.isEmpty {
                FlatCard {
                    EmptyNote(icon: "checkmark.circle", text: "No habits yet — add some in Profile › Settings and your streaks will show here.")
                }
            } else {
                ListCard {
                    ForEach(data.habits) { habit in
                        habitRow(habit)
                    }
                }
            }
        }
    }

    private func streakText(for habit: Habit) -> String {
        let n = data.streak(for: habit)
        switch habit.cadence {
        case .daily:
            return n == 1 ? "1 day" : "\(n) days"
        case .weekly:
            return n == 1 ? "1 week" : "\(n) weeks"
        }
    }

    private func habitRow(_ habit: Habit) -> some View {
        let subtitle: String = {
            if let amount = habit.amount, !amount.isEmpty {
                return "\(habit.cadence.label) · \(amount)"
            }
            return habit.cadence.label
        }()
        return HStack(spacing: 14) {
            Text(habit.emoji).font(.system(size: 20))
                .frame(width: 38, height: 38)
                .background(p.text.opacity(0.05), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name).font(.outfit(16, .semibold)).foregroundStyle(p.text).lineLimit(1)
                Text(subtitle).font(.outfit(13)).foregroundStyle(p.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(streakText(for: habit))
                    .font(.outfit(13, .semibold)).foregroundStyle(p.text).monospacedDigit()
                HStack(spacing: 5) {
                    ForEach(lastSevenDays(), id: \.self) { day in
                        Circle()
                            .fill(data.isDone(habit, on: day) ? p.primary : p.text.opacity(0.12))
                            .frame(width: 8, height: 8)
                    }
                }
                .accessibilityLabel("Last 7 days: \(lastSevenDoneCount(habit)) done")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private func lastSevenDays() -> [String] {
        (0..<7).reversed().compactMap { back in
            Calendar.current.date(byAdding: .day, value: -back, to: .now).map { DayKey.key($0) }
        }
    }

    private func lastSevenDoneCount(_ habit: Habit) -> Int {
        lastSevenDays().filter { data.isDone(habit, on: $0) }.count
    }
}

// MARK: - Add date goal sheet

struct ProgressAddDateGoalSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    @State private var emoji: String = ""
    @State private var date: Date = Calendar.current.date(byAdding: .day, value: 30, to: .now) ?? .now
    @State private var targetText: String = ""

    private var parsedKg: Double? {
        guard let v = Double(targetText.replacingOccurrences(of: ",", with: ".")) else { return nil }
        let kg = UnitFormat.kg(from: v, store.units)
        return (kg >= 20 && kg <= 400) ? kg : nil
    }

    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && parsedKg != nil }

    var body: some View {
        OmniSheet(title: "Add date goal") {
            FlatCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Name").font(.outfit(13, .medium)).foregroundStyle(p.muted)
                    TextField("Cancún trip", text: $name)
                        .font(.outfit(17)).foregroundStyle(p.text)
                }
            }
            FlatCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Emoji (optional)").font(.outfit(13, .medium)).foregroundStyle(p.muted)
                    TextField("🎯", text: $emoji)
                        .font(.outfit(17)).foregroundStyle(p.text)
                }
            }
            FlatCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Date").font(.outfit(13, .medium)).foregroundStyle(p.muted)
                    DatePicker("Goal date", selection: $date,
                               in: (Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now)...,
                               displayedComponents: .date)
                        .labelsHidden().tint(p.primary)
                }
            }
            FlatCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Target weight").font(.outfit(13, .medium)).foregroundStyle(p.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        TextField("0", text: $targetText)
                            .font(.outfit(17)).foregroundStyle(p.text)
                            .keyboardType(.decimalPad)
                        Text(UnitFormat.weightUnit(store.units)).font(.outfit(15, .medium)).foregroundStyle(p.muted)
                    }
                    if !targetText.isEmpty, parsedKg == nil {
                        Text("Enter a weight between \(UnitFormat.weight(20, store.units, decimals: 0)) and \(UnitFormat.weight(400, store.units, decimals: 0)).")
                            .font(.outfit(13)).foregroundStyle(p.warning)
                    }
                }
            }
            PrimaryButton(title: "Add goal", icon: "plus", disabled: !canSave) {
                guard let kg = parsedKg else { return }
                let trimmedEmoji = emoji.trimmingCharacters(in: .whitespaces)
                data.addDateGoal(DateGoal(
                    name: name.trimmingCharacters(in: .whitespaces),
                    emoji: trimmedEmoji.isEmpty ? "🎯" : trimmedEmoji,
                    date: date, targetKg: kg))
                Haptics.success()
                store.showToast("Date goal added.")
                dismiss()
            }
        }
        .onAppear {
            if targetText.isEmpty {
                targetText = UnitFormat.weightValue(store.profile.targetWeightKg ?? store.profile.weightKg, store.units)
                    .formatted(.number.precision(.fractionLength(0...1)))
            }
        }
        .presentationDetents([.large])
    }
}

// MARK: - Log weight sheet

struct ProgressLogWeightSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""
    @FocusState private var focused: Bool

    private var parsedKg: Double? {
        guard let v = Double(text.replacingOccurrences(of: ",", with: ".")) else { return nil }
        let kg = UnitFormat.kg(from: v, store.units)
        return (kg >= 20 && kg <= 400) ? kg : nil
    }

    var body: some View {
        ProgressSheetShell(title: "Log weight") {
            VStack(alignment: .leading, spacing: 18) {
                Text("Today’s weigh-in").font(.outfit(15)).foregroundStyle(p.muted)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("0", text: $text)
                        .font(.sora(64, .heavy)).foregroundStyle(p.text)
                        .keyboardType(.decimalPad).focused($focused)
                        .frame(width: 190)
                    Text(UnitFormat.weightUnit(store.units)).font(.sora(22, .bold)).foregroundStyle(p.muted)
                }
                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .background(p.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                if let kg = parsedKg {
                    Text("That’s \(UnitFormat.weight(kg, store.units)).").font(.outfit(14, .medium)).foregroundStyle(p.primary)
                } else if !text.isEmpty {
                    Text("Enter a weight between \(UnitFormat.weight(20, store.units, decimals: 0)) and \(UnitFormat.weight(400, store.units, decimals: 0)).")
                        .font(.outfit(13)).foregroundStyle(p.warning)
                }
                let todayKg = store.data.weights.first { $0.day == DayKey.today }?.kg
                if let todayKg {
                    Text("You already logged \(UnitFormat.weight(todayKg, store.units)) today — saving replaces it.")
                        .font(.outfit(13)).foregroundStyle(p.muted)
                }
                PrimaryButton(title: "Save weight", icon: "checkmark", disabled: parsedKg == nil) {
                    guard let kg = parsedKg else { return }
                    store.logWeight(kg: kg)
                    store.showToast("Weight logged — nice check-in.")
                    dismiss()
                }
                SecondaryButton(title: "Cancel") { dismiss() }
                Spacer()
            }
        }
        .onAppear {
            if let kg = store.data.weights.first(where: { $0.day == DayKey.today })?.kg {
                text = UnitFormat.weightValue(kg, store.units).formatted(.number.precision(.fractionLength(0...1)))
            } else {
                text = UnitFormat.weightValue(store.profile.weightKg, store.units).formatted(.number.precision(.fractionLength(0...1)))
            }
            focused = true
        }
        .getEnvironmentRestore()
    }
}

// MARK: - Target weight sheet

struct ProgressTargetWeightSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""

    private var suggestedKg: Double {
        let m = store.profile.heightCm / 100
        if store.profile.bmi > 25 { return 24.9 * m * m }
        return store.profile.targetWeightKg ?? store.profile.weightKg
    }

    private var parsedKg: Double? {
        guard let v = Double(text.replacingOccurrences(of: ",", with: ".")) else { return nil }
        let kg = UnitFormat.kg(from: v, store.units)
        return (kg >= 20 && kg <= 400) ? kg : nil
    }

    var body: some View {
        ProgressSheetShell(title: "Target weight") {
            VStack(alignment: .leading, spacing: 18) {
                Text("Omni will draw this as a dashed line on your weight chart.")
                    .font(.outfit(14)).foregroundStyle(p.muted)
                Button {
                    Haptics.tap()
                    text = UnitFormat.weightValue(suggestedKg, store.units).formatted(.number.precision(.fractionLength(0...1)))
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles").foregroundStyle(p.primary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.profile.bmi > 25 ? "Suggested: BMI 24.9 weight" : "Suggested: stay near current")
                                .font(.outfit(14, .semibold)).foregroundStyle(p.text)
                            Text(UnitFormat.weight(suggestedKg, store.units)).font(.sora(18, .bold)).foregroundStyle(p.primary)
                        }
                        Spacer()
                        Text("Use").font(.outfit(13, .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 7).background(p.primary, in: .capsule)
                    }
                    .padding(16).background(p.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                }.buttonStyle(.bounce)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("0", text: $text).font(.sora(52, .heavy)).foregroundStyle(p.text)
                        .keyboardType(.decimalPad).frame(width: 170)
                    Text(UnitFormat.weightUnit(store.units)).font(.sora(20, .bold)).foregroundStyle(p.muted)
                }
                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .background(p.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))

                PrimaryButton(title: "Save target", icon: "target", disabled: parsedKg == nil) {
                    guard let kg = parsedKg else { return }
                    var prof = store.profile; prof.targetWeightKg = kg; store.profile = prof
                    Haptics.success(); store.showToast("Target set at \(UnitFormat.weight(kg, store.units)).")
                    dismiss()
                }
                if store.profile.targetWeightKg != nil {
                    SecondaryButton(title: "Remove target") {
                        var prof = store.profile; prof.targetWeightKg = nil; store.profile = prof
                        store.showToast("Target removed."); dismiss()
                    }
                }
                SecondaryButton(title: "Cancel") { dismiss() }
                Spacer()
            }
        }
        .onAppear {
            if let t = store.profile.targetWeightKg {
                text = UnitFormat.weightValue(t, store.units).formatted(.number.precision(.fractionLength(0...1)))
            }
        }
        .getEnvironmentRestore()
    }
}

// MARK: - Badge detail (kept; badges now live in Profile › Me)

struct ProgressBadgeDetailSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    let badge: Badge
    private var record: BadgeRecord? { store.data.badges.first { $0.id == badge.id } }

    var body: some View {
        ProgressSheetShell(title: badge.title) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 16) {
                    Text(badge.emoji).font(.system(size: 52))
                        .frame(width: 88, height: 88)
                        .background(Circle().fill(record != nil ? p.primary.opacity(0.14) : p.text.opacity(0.07)))
                        .opacity(record != nil ? 1 : 0.4).grayscale(record != nil ? 0 : 1)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(record != nil ? "Earned" : "Locked").font(.sora(20, .bold))
                            .foregroundStyle(record != nil ? p.success : p.muted)
                        Text(badge.hint).font(.outfit(15)).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
                        if let record {
                            Text("Earned \(record.earnedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.outfit(13, .medium)).foregroundStyle(p.text)
                        }
                    }
                }
                FlatCard {
                    Text(record != nil ? "Nice work — this one’s in your collection for good." : "Finish the challenge above and this badge will light up in full colour.")
                        .font(.outfit(14)).foregroundStyle(p.muted)
                }
                Spacer()
            }
        }
        .getEnvironmentRestore()
    }
}

// Sheets opened from Progress already receive store/palette from ContentView's sheet
// chain indirectly via ProgressSheetShell re-injection; this no-op keeps call sites tidy.
private extension View {
    func getEnvironmentRestore() -> some View { self }
}
