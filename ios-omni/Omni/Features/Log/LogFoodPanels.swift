import SwiftUI

// MARK: - Failure card

struct LogFailureCard: View {
    @Environment(\.palette) private var p
    let message: String
    var methods: [LogMethod] = []
    var onMethod: (LogMethod) -> Void = { _ in }
    var onRetry: (() -> Void)? = nil
    var onManual: () -> Void

    var body: some View {
        FlatCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.warning)
                    Text("Hmm, that didn't work.").font(.sora(16, .bold)).foregroundStyle(p.text)
                }
                Text(message).font(.outfit(14)).foregroundStyle(p.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if onRetry == nil {
                    Text("Try another way:").font(.outfit(13, .semibold)).foregroundStyle(p.muted)
                }
                HStack(spacing: 8) {
                    if let onRetry { chip("Try again", "arrow.clockwise", onRetry) }
                    ForEach(methods) { m in
                        chip(m.title, m.icon) { onMethod(m) }
                    }
                    chip("Enter by hand", "pencil", onManual)
                }
            }
        }
    }

    private func chip(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(title).font(.outfit(13, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(p.accentText)
            .padding(.horizontal, 12).frame(height: 36)
            .background(p.primary.opacity(0.14), in: .capsule)
        }
        .buttonStyle(.bounce)
    }
}

// MARK: - Food tab

struct LogFoodTab: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var dayKey: String
    @Binding var editingEntry: FoodEntry?
    let onSaveMeal: (MealType) -> Void

    @State private var meal: MealType = .guess()
    @State private var showType = false
    @State private var typeText = ""
    @State private var typing = false
    @State private var typeError: String?
    @State private var search = FoodSearchModel()
    @State private var selected: [UUID: FoodItem] = [:]
    @StateObject private var dictation = LogDictationManager()
    @FocusState private var typeFocused: Bool

    private var isToday: Bool { dayKey == DayKey.today }
    private var dayFoods: [FoodEntry] { store.foods(on: dayKey) }
    private var panelActive: Bool { showType || search.phase != .idle || !search.trimmed.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            HomeDateSwitcher(dayKey: $dayKey).riseIn(0)
            calorieCard.riseIn(0.03)
            if dayFoods.isEmpty {
                FlatCard {
                    EmptyNote(icon: "fork.knife", text: isToday
                              ? "Nothing logged today yet. Snap, type or search to add your first food."
                              : "Nothing logged this day.")
                }
            }
            quickRow.riseIn(0.06)
            if panelActive { mealPills }
            if showType { typePanel }
            if let typeError, showType {
                LogFailureCard(message: typeError, methods: [.photo, .barcode]) { store.openLog($0, day: dayKey, meal: meal) } onManual: { enterByHand() }
            }
            usualRow
            searchPanel.riseIn(0.09)
            snapCard.riseIn(0.12)
            foodList
            mealPlan
        }
        .onChange(of: dictation.transcript) { _, new in if !new.isEmpty { typeText = new } }
        .onChange(of: dayKey) { _, _ in meal = .guess() }
    }

    // MARK: Calorie card

    private var calorieCard: some View {
        let t = store.totals(on: dayKey)
        let target = store.profile.targets.calories
        return FlatCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(t.calories.cal).font(.sora(28, .bold)).foregroundStyle(p.text).monospacedDigit()
                    Text("of \(target.cal) cal").font(.outfit(14)).foregroundStyle(p.muted)
                    Spacer()
                    Text(target > t.calories ? "\((target - t.calories).cal) left" : "Goal reached")
                        .font(.outfit(13, .semibold)).foregroundStyle(target > t.calories ? p.accentText : p.success)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(p.border.opacity(0.5))
                        Capsule().fill(p.primary).frame(width: geo.size.width * (target > 0 ? min(1, t.calories / target) : 0))
                    }
                }.frame(height: 8)
                HStack(spacing: 14) {
                    macro("P", t.protein, p.protein); macro("C", t.carbs, p.carbs); macro("F", t.fat, p.fat)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func macro(_ l: String, _ v: Double, _ c: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(c).frame(width: 7, height: 7)
            Text("\(l) \(v.g)").font(.outfit(13, .medium)).foregroundStyle(p.muted).monospacedDigit()
        }
    }

    // MARK: Quick row

    private var quickRow: some View {
        FlatCard {
            HStack(spacing: 4) {
                quick("Snap photo", "camera.fill") { Haptics.tap(); store.openLog(.photo, day: dayKey, meal: meal) }
                quick("Type it", "keyboard") {
                    Haptics.tap()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showType.toggle() }
                    if showType { typeFocused = true }
                }
                quick("Scan barcode", "barcode.viewfinder") { Haptics.tap(); store.openLog(.barcode, day: dayKey, meal: meal) }
            }
        }
    }

    private func quick(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(p.accentText)
                    .frame(width: 38, height: 38).background(p.primary.opacity(0.14), in: .circle)
                Text(title).font(.outfit(13, .semibold)).foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity).contentShape(.rect)
        }
        .buttonStyle(.bounce)
        .accessibilityLabel(title)
    }

    private var mealPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(MealType.allCases) { m in
                    Button {
                        Haptics.tap()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { meal = m }
                    } label: {
                        Text(m.title).font(.outfit(14, .semibold))
                            .foregroundStyle(meal == m ? p.pillSelectedText : p.muted)
                            .padding(.horizontal, 16).frame(height: 36)
                            .background(meal == m ? p.pillSelected : p.pillTrack, in: .capsule)
                    }
                    .buttonStyle(.bounce)
                    .accessibilityAddTraits(meal == m ? .isSelected : [])
                }
            }
        }
        .transition(.opacity)
    }

    // MARK: Type it

    private var typePanel: some View {
        FlatCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Type what you ate").font(.sora(17, .bold)).foregroundStyle(p.text)
                HStack(spacing: 8) {
                    TextField("2 eggs and toast", text: $typeText, axis: .vertical)
                        .font(.outfit(16)).foregroundStyle(p.text).focused($typeFocused)
                        .lineLimit(1...4)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(p.pillTrack, in: .rect(cornerRadius: 16, style: .continuous))
                    Button {
                        Haptics.tap(); dictation.toggle()
                    } label: {
                        Image(systemName: dictation.isListening ? "mic.fill" : "mic")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(dictation.isListening ? .white : p.accentText)
                            .frame(width: 44, height: 44)
                            .background(dictation.isListening ? p.primary : p.primary.opacity(0.14), in: .circle)
                    }
                    .buttonStyle(.bounce)
                    .accessibilityLabel(dictation.isListening ? "Stop dictation" : "Dictate")
                }
                if let reason = dictation.unavailableReason {
                    Text(reason).font(.outfit(13)).foregroundStyle(p.warning)
                }
                if typing {
                    HStack(spacing: 8) { ProgressView().tint(p.primary); Text("Working it out…").font(.outfit(14)).foregroundStyle(p.muted) }
                }
                PrimaryButton(title: "Add", icon: "plus", isLoading: typing,
                              disabled: typeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { analyzeText() }
                AILabel()
            }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func analyzeText() {
        let trimmed = typeText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, store.allow(.text) else { return }
        dictation.stop()
        typing = true; typeError = nil
        store.bumpUsage("text")
        Task {
            do {
                let r = try await AIClient.json(
                    LogAIItemsResponse.self, system: LogAIParsing.systemPrompt,
                    user: "Parse this description of a meal into individual food items with estimated portions: \"\(trimmed)\". \(store.aiUserContext)")
                let items = LogAIParsing.items(from: r)
                typing = false
                if items.isEmpty {
                    typeError = "We couldn't find food in that description. Try adding details like portions."
                } else {
                    typeText = ""; showType = false
                    store.openReview(items, source: .text, day: dayKey, meal: meal)
                }
            } catch {
                typing = false
                typeError = "We couldn't read that meal. Check your connection and try again."
            }
        }
    }

    private func enterByHand() {
        let name = typeText.trimmingCharacters(in: .whitespacesAndNewlines)
        store.openReview([FoodItem(name: name, serving: "", calories: 0, protein: 0, carbs: 0, fat: 0)],
                         source: .text, day: dayKey, meal: meal)
    }

    // MARK: Usual

    private var usual: [FoodItem] {
        let foods = store.data.foods.filter { $0.meal == meal }
        let groups = Dictionary(grouping: foods) { $0.item.name.lowercased() }
        return groups.values
            .map { g -> (Int, Date, FoodItem) in
                let latest = g.max { $0.date < $1.date }!
                return (g.count, latest.date, latest.item)
            }
            .sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 > $1.1 }
            .prefix(3).map { $0.2 }
    }

    @ViewBuilder private var usualRow: some View {
        let list = usual
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(title: "Usual for \(meal.title.lowercased())")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(list) { item in
                            Button {
                                Haptics.tap()
                                var copy = item; copy.id = UUID()
                                store.openReview([copy], source: .saved, day: dayKey, meal: meal)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.outfit(14, .semibold)).foregroundStyle(p.text).lineLimit(1)
                                    Text("\(item.calories.cal) cal" + (item.serving.isEmpty ? "" : " · \(item.serving)"))
                                        .font(.outfit(12)).foregroundStyle(p.muted).lineLimit(1)
                                }
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .background(p.card, in: .rect(cornerRadius: 18, style: .continuous))
                            }
                            .buttonStyle(.bounce)
                            .accessibilityLabel("Add usual \(item.name)")
                        }
                    }
                }
            }
        }
    }

    // MARK: Search

    private var searchPanel: some View {
        FlatCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Search for a food").font(.sora(17, .bold)).foregroundStyle(p.text)
                    Spacer()
                    Button {
                        Haptics.tap(); store.openLog(.saved, day: dayKey, meal: meal)
                    } label: {
                        Label("Saved", systemImage: "bookmark.fill").font(.outfit(13, .semibold))
                            .foregroundStyle(p.accentText).padding(.horizontal, 12).frame(height: 32)
                            .background(p.primary.opacity(0.14), in: .capsule)
                    }
                    .buttonStyle(.bounce)
                }
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(p.muted)
                    TextField("Search foods", text: $search.query)
                        .font(.outfit(16)).foregroundStyle(p.text)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    if !search.query.isEmpty {
                        Button { search.clear(); selected = [:] } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(p.muted)
                        }.accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 14).frame(height: 46)
                .background(p.pillTrack, in: .rect(cornerRadius: 16, style: .continuous))

                switch search.phase {
                case .idle: EmptyView()
                case .loading:
                    HStack(spacing: 8) { ProgressView().tint(p.primary); Text("Searching…").font(.outfit(14)).foregroundStyle(p.muted) }
                case .empty:
                    VStack(alignment: .leading, spacing: 10) {
                        Text("No matches. Try different words or estimate with AI.").font(.outfit(14)).foregroundStyle(p.muted)
                        SecondaryButton(title: "Estimate with AI", icon: "sparkles") { estimateFromSearch() }
                    }
                case .error:
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Food search isn't responding right now.").font(.outfit(14)).foregroundStyle(p.muted)
                        HStack(spacing: 10) {
                            SecondaryButton(title: "Try again", icon: "arrow.clockwise") { search.retry() }
                            SecondaryButton(title: "Estimate with AI", icon: "sparkles") { estimateFromSearch() }
                        }
                    }
                case .results:
                    VStack(spacing: 0) {
                        ForEach(search.results) { r in resultRow(r) }
                    }
                    if !selected.isEmpty {
                        PrimaryButton(title: "Review \(selected.count) food\(selected.count == 1 ? "" : "s")", icon: "checkmark") {
                            let items = search.results.compactMap { selected[$0.id] }
                            store.openReview(items, source: .search, day: dayKey, meal: meal)
                            selected = [:]; search.clear()
                        }
                    }
                    Text("Food data © Open Food Facts contributors" + (search.usedUSDA ? "\nNutrition data from USDA FoodData Central" : ""))
                        .font(.outfit(11)).foregroundStyle(p.muted)
                }
            }
        }
    }

    private func resultRow(_ r: FoodSearchResult) -> some View {
        let on = selected[r.id] != nil
        return Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                if on { selected[r.id] = nil } else { selected[r.id] = r.item }
            }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.item.name).font(.outfit(15, .semibold)).foregroundStyle(p.text).lineLimit(2)
                    Text("\(r.item.calories.cal) cal" + (r.item.serving.isEmpty ? "" : " · \(r.item.serving)"))
                        .font(.outfit(12)).foregroundStyle(p.muted).lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(on ? .white : p.accentText)
                    .rotationEffect(.degrees(on && !reduceMotion ? 45 : 0))
                    .frame(width: 32, height: 32)
                    .background(on ? p.primary : p.primary.opacity(0.14), in: .circle)
            }
            .padding(.vertical, 8).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(r.item.name), \(r.item.calories.cal) calories")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func estimateFromSearch() {
        typeText = search.trimmed
        withAnimation { showType = true }
        search.clear(); selected = [:]
        if !typeText.isEmpty { analyzeText() }
    }

    // MARK: Snap card

    private var snapCard: some View {
        let left = store.photoScansLeft
        return FlatCard {
            HStack(spacing: 12) {
                Image(systemName: "camera.viewfinder").font(.system(size: 20, weight: .semibold)).foregroundStyle(p.accentText)
                    .frame(width: 44, height: 44).background(p.primary.opacity(0.14), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Snap your meal").font(.sora(16, .bold)).foregroundStyle(p.text)
                    Text(store.profile.isPremium ? "\(left) scans left today" : "\(left) free scan\(left == 1 ? "" : "s") left")
                        .font(.outfit(13)).foregroundStyle(p.muted)
                }
                Spacer()
                Button { Haptics.tap(); store.openLog(.photo, day: dayKey, meal: meal) } label: {
                    Text("Snap").font(.outfit(14, .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 18).frame(height: 38).background(p.primary, in: .capsule)
                }.buttonStyle(.bounce)
            }
        }
    }

    // MARK: Food list

    @ViewBuilder private var foodList: some View {
        if !dayFoods.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: isToday ? "Today" : "This day")
                ListCard {
                    ForEach(dayFoods) { entry in
                        Button { editingEntry = entry } label: {
                            LogFoodRow(entry: entry).padding(.horizontal, 20).padding(.vertical, 12).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button { editingEntry = entry } label: { Label("Edit", systemImage: "pencil") }
                            Button { Haptics.tap(); onSaveMeal(entry.meal) } label: { Label("Save as meal", systemImage: "bookmark") }
                            Button(role: .destructive) { store.deleteFood(entry.id) } label: { Label("Delete", systemImage: "trash") }
                        }
                        .accessibilityLabel("\(entry.item.name), \(entry.item.calories.cal) calories. Tap to edit.")
                    }
                }
            }
        }
    }

    // MARK: Meal plan

    private var mealPlan: some View {
        let target = store.profile.targets.calories
        let shares: [MealType: Double] = [.breakfast: 0.25, .lunch: 0.30, .dinner: 0.30, .snacks: 0.15]
        return VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "Meal plan")
            ListCard {
                ForEach(MealType.allCases) { m in
                    let eaten = dayFoods.filter { $0.meal == m }.reduce(0.0) { $0 + $1.item.calories }
                    let goal = target * (shares[m] ?? 0.25)
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.title).font(.outfit(15, .semibold)).foregroundStyle(p.text)
                            Text("\(eaten.cal) / \(goal.cal) cal").font(.outfit(12)).foregroundStyle(p.muted).monospacedDigit()
                        }
                        Spacer()
                        Button {
                            Haptics.tap(); meal = m; store.openLog(nil, day: dayKey, meal: m)
                        } label: {
                            Text("Add").font(.outfit(13, .semibold)).foregroundStyle(p.accentText)
                                .padding(.horizontal, 14).frame(height: 32).background(p.primary.opacity(0.14), in: .capsule)
                        }.buttonStyle(.bounce).accessibilityLabel("Add \(m.title.lowercased())")
                    }
                    .padding(.horizontal, 20).padding(.vertical, 12)
                }
            }
        }
    }
}

// MARK: - Sleep card

struct LogSleepCard: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    let onLog: () -> Void

    var body: some View {
        let goal = store.profile.sleepGoalHours > 0 ? store.profile.sleepGoalHours : 8
        let last = store.sleep(on: DayKey.today)
        FlatCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "moon.fill").foregroundStyle(p.accentText)
                        .frame(width: 38, height: 38).background(p.primary.opacity(0.14), in: .circle)
                    Text("Sleep").font(.sora(17, .bold)).foregroundStyle(p.text)
                    Spacer()
                    Button { Haptics.tap(); onLog() } label: {
                        Text("Log sleep").font(.outfit(14, .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 16).frame(height: 36).background(p.primary, in: .capsule)
                    }.buttonStyle(.bounce)
                }
                if let last {
                    Text("\(hoursText(last.hours)) hours / \(hoursText(goal)) hour goal")
                        .font(.sora(16, .bold)).foregroundStyle(p.text)
                    Text("Last night, at your own pace." + (last.quality.map { " Rested: \($0)/5." } ?? ""))
                        .font(.outfit(13)).foregroundStyle(p.muted)
                } else {
                    Text("A fresh check-in").font(.sora(16, .bold)).foregroundStyle(p.text)
                    Text("Log last night whenever you're ready.").font(.outfit(13)).foregroundStyle(p.muted)
                }
            }
        }
    }

    private func hoursText(_ h: Double) -> String {
        let r = (h * 10).rounded() / 10
        return r == r.rounded() ? "\(Int(r))" : String(format: "%.1f", r)
    }
}
