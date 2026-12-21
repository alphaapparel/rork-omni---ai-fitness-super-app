import SwiftUI

// MARK: - Log tab

enum LogTab: String, PillTabItem {
    case food, water, sleep, weight
    var title: String {
        switch self {
        case .food: "Food"
        case .water: "Water"
        case .sleep: "Sleep"
        case .weight: "Weight"
        }
    }
}

struct LogView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    @RememberedTab("log") private var tab: LogTab = .food
    @State private var dayKey: String = DayKey.today
    @State private var editingEntry: FoodEntry?
    @State private var saveMealFor: MealType?
    @State private var saveMealName = ""
    @State private var showWaterGoal = false
    @State private var showSleepLog = false
    @State private var showLogWeight = false
    @State private var showAllWeights = false

    private var dayFoods: [FoodEntry] { store.foods(on: dayKey) }
    private var isToday: Bool { dayKey == DayKey.today }

    var body: some View {
        MainScreen {
            LargeTitle(title: "Log")
        } tabs: {
            PillTabs(selection: $tab)
        } content: {
            Group {
                switch tab {
                case .food: foodTab
                case .water: waterTab
                case .sleep: sleepTab
                case .weight: weightTab
                }
            }
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.2), value: tab)
        .onAppear { dayKey = DayKey.today }
        .sheet(item: $editingEntry) { entry in
            LogItemEditorSheet(entry: entry)
                .environment(store)
                .environment(\.palette, store.palette)
        }
        .sheet(isPresented: $showWaterGoal) {
            HomeWaterGoalSheet()
                .environment(store)
                .environment(\.palette, store.palette)
        }
        .sheet(isPresented: $showSleepLog) {
            LogSleepSheet()
                .environment(store)
                .environment(\.palette, store.palette)
        }
        .sheet(isPresented: $showLogWeight) {
            ProgressLogWeightSheet()
                .environment(store)
                .environment(\.palette, store.palette)
        }
        .sheet(isPresented: $showAllWeights) {
            allWeightsSheet
                .environment(store)
                .environment(\.palette, store.palette)
        }
        .alert("Save as meal", isPresented: Binding(
            get: { saveMealFor != nil },
            set: { if !$0 { saveMealFor = nil } }
        )) {
            TextField("Meal name", text: $saveMealName)
            Button("Cancel", role: .cancel) { saveMealFor = nil }
            Button("Save meal") { commitSaveMeal() }
        } message: {
            Text("These \(saveMealFor?.title.lowercased() ?? "") foods will be saved as one meal you can log again in one tap.")
        }
    }

    // MARK: - Food tab

    private var foodTab: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            LogFoodTab(dayKey: $dayKey, editingEntry: $editingEntry) { meal in
                saveMealName = "\(meal.title) favourite"
                saveMealFor = meal
            }
            LogSleepCard { showSleepLog = true }
        }
    }

    private func commitSaveMeal() {
        guard let meal = saveMealFor else { saveMealFor = nil; return }
        let name = saveMealName.trimmingCharacters(in: .whitespacesAndNewlines)
        let items = dayFoods.filter { $0.meal == meal }.map(\.item)
        guard !items.isEmpty else { saveMealFor = nil; return }
        guard store.allow(.savedMeal) else { saveMealFor = nil; return }
        let finalName = name.isEmpty ? "\(meal.title) favourite" : name
        store.data.savedMeals.append(SavedMeal(name: finalName, items: items))
        Haptics.success()
        store.showToast("\(finalName) saved")
        saveMealFor = nil
    }

    // MARK: - Water tab

    private var waterToday: Double { store.water(on: DayKey.today) }
    private var waterGoal: Double { store.profile.waterGoalMl > 0 ? store.profile.waterGoalMl : 2000 }
    private var hasWaterToday: Bool { store.data.water.contains { $0.day == DayKey.today } }

    private var waterTab: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            WaterCard()
                .riseIn(0)

            ListCard {
                NavListRow(icon: "drop.fill", iconTint: p.water, title: "Edit goal",
                           value: UnitFormat.water(waterGoal, store.units)) {
                    showWaterGoal = true
                }
            }
            .riseIn(0.05)
        }
    }

    private func waterAddButton(title: String, amount: Double, action: @escaping () -> Void) -> some View {
        Button {
            action()
        } label: {
            VStack(spacing: 1) {
                Text(title).font(.outfit(14, .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(UnitFormat.water(amount, store.units))
                    .font(.outfit(11)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(p.water, in: .capsule)
        }
        .buttonStyle(.bounce)
        .accessibilityLabel("Add \(title) of water")
    }

    // MARK: - Sleep tab

    private var sleepGoalHours: Double { store.profile.sleepGoalHours > 0 ? store.profile.sleepGoalHours : 8 }
    private var lastNight: SleepEntry? { store.sleep(on: DayKey.today) }
    private var recentSleep: [SleepEntry] {
        store.data.sleep.sorted { $0.dateForSort > $1.dateForSort }
    }

    private var sleepTab: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            LogSleepCard { showSleepLog = true }
                .riseIn(0)

            if !recentSleep.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel(title: "Last 7 nights")
                    ListCard {
                        ForEach(Array(recentSleep.prefix(7))) { entry in
                            sleepRow(entry)
                        }
                    }
                }
                .riseIn(0.05)
            }

        }
    }

    private func sleepRow(_ entry: SleepEntry) -> some View {
        ListRow(icon: "moon.fill", title: sleepDateLabel(entry), subtitle: sleepSubtitle(entry)) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(formatHours(entry.hours))
                    .font(.sora(15, .bold))
                    .foregroundStyle(entry.hours >= sleepGoalHours ? p.success : p.text)
                    .monospacedDigit()
                    .lineLimit(1)
                Text("h").font(.outfit(12)).foregroundStyle(p.muted)
            }
        }
    }

    private func sleepSubtitle(_ entry: SleepEntry) -> String {
        var parts = ["\(entry.bedtime.formatted(date: .omitted, time: .shortened)) – \(entry.wake.formatted(date: .omitted, time: .shortened))"]
        if let quality = entry.quality { parts.append("Quality \(quality)/5") }
        return parts.joined(separator: " · ")
    }

    private func sleepDateLabel(_ entry: SleepEntry) -> String {
        if entry.day == DayKey.today { return "Last night" }
        guard let date = DayKey.date(entry.day) else { return entry.day }
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        if Calendar.current.isDate(date, inSameDayAs: yesterday) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    // MARK: - Weight tab

    private var weightsDesc: [WeightEntry] {
        store.data.weights.sorted { $0.date > $1.date }
    }
    private var latestWeight: WeightEntry? { weightsDesc.first }

    private var weightTab: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            FlatCard {
                HStack(spacing: 12) {
                    Image(systemName: "scalemass.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(p.accentText)
                        .frame(width: 38, height: 38)
                        .background(p.primary.opacity(0.14), in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Latest weight")
                            .font(.outfit(13, .medium))
                            .foregroundStyle(p.muted)
                        Text(UnitFormat.weight(latestWeight?.kg ?? store.profile.weightKg, store.units))
                            .font(.sora(24, .bold))
                            .foregroundStyle(p.text)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    Spacer(minLength: 8)
                    if let latestWeight {
                        Text(latestWeight.day == DayKey.today ? "Today" : (DayKey.date(latestWeight.day)?.formatted(.dateTime.month(.abbreviated).day()) ?? ""))
                            .font(.outfit(13, .medium))
                            .foregroundStyle(p.muted)
                            .lineLimit(1)
                    } else {
                        Text("Profile")
                            .font(.outfit(13, .medium))
                            .foregroundStyle(p.muted)
                    }
                }
            }
            .riseIn(0)

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(
                    title: "Recent weigh-ins",
                    seeAll: weightsDesc.count > 5 ? { showAllWeights = true } : nil
                )
                ListCard {
                    if weightsDesc.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            EmptyNote(icon: "scalemass.fill", text: "No weigh-ins yet. Log your first one below and it will show up here.")
                                .padding(20)
                        }
                    } else {
                        ForEach(Array(weightsDesc.prefix(5).enumerated()), id: \.element.id) { index, entry in
                            weightRow(entry: entry, olderKg: weightsDesc[safe: index + 1]?.kg)
                        }
                    }
                }
            }
            .riseIn(0.05)

            PrimaryButton(title: "Log weight", icon: "plus") { showLogWeight = true }
                .riseIn(0.1)
        }
    }

    private func weightRow(entry: WeightEntry, olderKg: Double?) -> some View {
        ListRow(
            icon: "scalemass.fill",
            title: UnitFormat.weight(entry.kg, store.units),
            subtitle: weightDateLabel(entry)
        ) {
            if let olderKg {
                let delta = entry.kg - olderKg
                if abs(delta) >= 0.05 {
                    Text("\(delta < 0 ? "−" : "+")\(UnitFormat.weight(abs(delta), store.units))")
                        .font(.outfit(13, .semibold))
                        .foregroundStyle(delta < 0 ? p.success : p.warning)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
    }

    private func weightDateLabel(_ entry: WeightEntry) -> String {
        if entry.day == DayKey.today { return "Today" }
        guard let date = DayKey.date(entry.day) else { return entry.day }
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        if Calendar.current.isDate(date, inSameDayAs: yesterday) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private var allWeightsSheet: some View {
        OmniSheet(title: "All weigh-ins") {
            ListCard {
                ForEach(Array(weightsDesc.enumerated()), id: \.element.id) { index, entry in
                    weightRow(entry: entry, olderKg: weightsDesc[safe: index + 1]?.kg)
                }
            }
        }
    }

    // MARK: - Helpers

    private func formatHours(_ hours: Double) -> String {
        let h = Int(hours)
        let m = Int((hours - Double(h)) * 60)
        if m == 0 { return "\(h)h" }
        return "\(h)h \(m)m"
    }
}

private extension SleepEntry {
    var dateForSort: Date { DayKey.date(day) ?? wake }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Sleep log sheet

struct LogSleepSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @State private var night: Date = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
    @State private var byTimes = false
    @State private var totalHours: Double = 8
    @State private var bed: Date = Calendar.current.date(bySettingHour: 23, minute: 0, second: 0, of: .now) ?? .now
    @State private var wakeT: Date = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: .now) ?? .now
    @State private var rested: Int? = nil
    @State private var loaded = false

    private var yesterday: Date { Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now }

    private var hours: Double {
        if !byTimes { return (totalHours * 100).rounded() / 100 }
        let cal = Calendar.current
        let b = cal.dateComponents([.hour, .minute], from: bed)
        let w = cal.dateComponents([.hour, .minute], from: wakeT)
        let bm = Double((b.hour ?? 0) * 60 + (b.minute ?? 0))
        let wm = Double((w.hour ?? 0) * 60 + (w.minute ?? 0))
        let mins = (wm - bm + 1440).truncatingRemainder(dividingBy: 1440)
        return (mins / 60 * 100).rounded() / 100
    }
    private var valid: Bool { hours > 0 && hours <= 24 }

    var body: some View {
        OmniSheet(title: "Log sleep") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Night starting").font(.outfit(13, .semibold)).foregroundStyle(p.muted)
                DatePicker("Night starting", selection: $night, in: ...yesterday, displayedComponents: .date)
                    .labelsHidden().tint(p.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onChange(of: night) { _, _ in prefill() }
            }

            Picker("Mode", selection: $byTimes) {
                Text("Total hours").tag(false)
                Text("Bed & wake times").tag(true)
            }
            .pickerStyle(.segmented)

            if byTimes {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Bedtime").font(.outfit(13, .semibold)).foregroundStyle(p.muted)
                        DatePicker("Bedtime", selection: $bed, displayedComponents: .hourAndMinute).labelsHidden().tint(p.primary)
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Wake").font(.outfit(13, .semibold)).foregroundStyle(p.muted)
                        DatePicker("Wake", selection: $wakeT, displayedComponents: .hourAndMinute).labelsHidden().tint(p.primary)
                    }
                }
            } else {
                HStack {
                    Text("Hours").font(.outfit(14, .medium)).foregroundStyle(p.muted)
                    Spacer()
                    Stepper(value: $totalHours, in: 0.25...24, step: 0.25) {
                        Text(String(format: "%.2f", totalHours)).font(.sora(18, .bold)).foregroundStyle(p.text).monospacedDigit()
                    }
                    .fixedSize()
                }
            }

            Text("\(String(format: "%g", hours)) hours · wake time is the following morning when earlier than bedtime")
                .font(.outfit(13)).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                Text("How rested do you feel?").font(.outfit(14, .semibold)).foregroundStyle(p.text)
                Text("Optional · 1 to 5").font(.outfit(12)).foregroundStyle(p.muted)
                HStack(spacing: 8) {
                    ForEach(1...5, id: \.self) { n in
                        Button {
                            Haptics.tap()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { rested = (rested == n) ? nil : n }
                        } label: {
                            Text("\(n)").font(.sora(16, .bold))
                                .foregroundStyle(rested == n ? .white : p.text)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(rested == n ? p.primary : p.pillTrack, in: .rect(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.bounce)
                        .accessibilityLabel("Rested \(n) of 5")
                        .accessibilityAddTraits(rested == n ? .isSelected : [])
                    }
                }
            }

            PrimaryButton(title: "Save sleep", icon: "checkmark", disabled: !valid) { save() }
        }
        .onAppear { if !loaded { loaded = true; prefill() } }
    }

    private func at(_ base: Date, from time: Date) -> Date {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        return Calendar.current.date(bySettingHour: c.hour ?? 0, minute: c.minute ?? 0, second: 0, of: base) ?? base
    }

    private func prefill() {
        let wakeDay = Calendar.current.date(byAdding: .day, value: 1, to: night) ?? night
        if let e = store.sleep(on: DayKey.key(wakeDay)) {
            totalHours = (e.hours * 4).rounded() / 4
            bed = e.bedtime; wakeT = e.wake; rested = e.quality
        } else {
            rested = nil
        }
    }

    private func save() {
        guard valid else { return }
        let cal = Calendar.current
        let wakeDay = cal.date(byAdding: .day, value: 1, to: night) ?? night
        var wake: Date
        var bedtime: Date
        if byTimes {
            wake = at(wakeDay, from: wakeT)
            bedtime = wake.addingTimeInterval(-hours * 3600)
        } else {
            wake = cal.date(bySettingHour: 7, minute: 0, second: 0, of: wakeDay) ?? wakeDay
            bedtime = wake.addingTimeInterval(-hours * 3600)
        }
        store.logSleep(bedtime: bedtime, wake: wake, quality: rested)
        store.showToast("Sleep saved. Thanks for checking in.")
        dismiss()
    }
}
