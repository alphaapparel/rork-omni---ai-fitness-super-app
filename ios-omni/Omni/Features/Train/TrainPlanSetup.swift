import SwiftUI

// MARK: - Exercise picker (shared)

struct TrainExercisePickerView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    var onPick: (TrainExerciseDef) -> Void

    @State private var query = ""

    /// The person's own exercise names (from logged workouts and plans) that the built-in list lacks.
    private var ownDefs: [TrainExerciseDef] {
        var seen = Set(TrainLibrary.all.map { $0.name.lowercased() })
        var names: [String] = []
        let all = store.data.workouts.sorted { $0.date > $1.date }.flatMap { $0.exercises.map(\.name) }
            + (store.data.plan?.days.flatMap { $0.exercises.map(\.name) } ?? [])
        for n in all {
            let t = n.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, seen.insert(t.lowercased()).inserted else { continue }
            names.append(t)
        }
        let words = query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        return names.filter { n in words.allSatisfy { n.lowercased().contains($0) } }
            .map { TrainExerciseDef($0, "Yours", "Custom") }
    }

    private var results: [TrainExerciseDef] { ownDefs + TrainLibrary.search(query) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if query.isEmpty {
                        if !ownDefs.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("YOUR EXERCISES").font(.outfit(12, .bold)).foregroundStyle(p.muted).tracking(1.2)
                                GlassCard(padding: 6) {
                                    VStack(spacing: 0) {
                                        ForEach(Array(ownDefs.enumerated()), id: \.element.id) { idx, item in
                                            row(item)
                                            if idx < ownDefs.count - 1 { Divider().background(p.border).padding(.leading, 16) }
                                        }
                                    }
                                }
                            }
                        }
                        ForEach(TrainLibrary.groups, id: \.muscle) { group in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(group.muscle.uppercased()).font(.outfit(12, .bold)).foregroundStyle(p.muted).tracking(1.2)
                                GlassCard(padding: 6) {
                                    VStack(spacing: 0) {
                                        ForEach(Array(group.items.enumerated()), id: \.element.id) { idx, item in
                                            row(item)
                                            if idx < group.items.count - 1 { Divider().background(p.border).padding(.leading, 16) }
                                        }
                                    }
                                }
                            }
                            .riseIn(0.03)
                        }
                    } else if results.isEmpty {
                        Text("No exercises match “\(query)”.")
                            .font(.outfit(15)).foregroundStyle(p.muted)
                            .frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else {
                        GlassCard(padding: 6) {
                            VStack(spacing: 0) {
                                ForEach(Array(results.enumerated()), id: \.element.id) { idx, item in
                                    row(item)
                                    if idx < results.count - 1 { Divider().background(p.border).padding(.leading, 16) }
                                }
                            }
                        }
                    }
                    Spacer(minLength: 20)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 110)
            }
            .background { AuroraBackground() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.font(.outfit(15, .semibold)).foregroundStyle(p.primary)
                }
            }
            .searchable(text: $query, prompt: "Search exercises")
            .tint(p.primary)
        }
    }

    private func row(_ item: TrainExerciseDef) -> some View {
        Button {
            Haptics.medium()
            onPick(item)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.outfit(16, .semibold)).foregroundStyle(p.text)
                    Text(item.muscle == "Yours" ? "From your workouts" : "\(item.muscle) · \(item.equipment) · \(item.timed ? item.defaultReps : "\(item.defaultReps) reps")")
                        .font(.outfit(13)).foregroundStyle(p.muted)
                }
                Spacer()
                Image(systemName: "plus.circle.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(p.primary)
            }
            .padding(.horizontal, 12).padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.bounce)
    }
}

// MARK: - AI DTOs

nonisolated struct TrainAIPlanDTO: Decodable, Sendable {
    struct Ex: Decodable, Sendable {
        let name: String
        let sets: Int
        let reps: String
        let restSeconds: Int
        let cue: String?
    }
    struct Day: Decodable, Sendable {
        let weekday: Int
        let title: String
        let focus: String
        let isRest: Bool
        let exercises: [Ex]
    }
    struct Meal: Decodable, Sendable {
        let meal: String
        let name: String
        let serving: String
        let calories: Double
        let protein: Double
        let carbs: Double
        let fat: Double
    }
    struct MealDay: Decodable, Sendable {
        let weekday: Int
        let meals: [Meal]
    }
    struct Tg: Decodable, Sendable {
        let calories: Double
        let protein: Double
        let carbs: Double
        let fat: Double
    }
    let days: [Day]
    let mealPlan: [MealDay]
    let targets: Tg
}

// MARK: - Plan setup (AI)

struct TrainPlanSetupView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Phase { case form, generating, review }

    @State private var answers = PlanAnswers()
    @State private var phase: Phase = .form
    @State private var generated: WorkoutPlan? = nil
    @State private var clampNote: String? = nil
    @State private var errorText: String? = nil

    private let goals: [(title: String, subtitle: String, icon: String)] = [
        ("Lose fat", "Steady fat loss while keeping muscle", "flame.fill"),
        ("Build muscle", "Strength training with a light surplus", "dumbbell.fill"),
        ("Recomp", "Lose fat and gain muscle at maintenance", "arrow.left.arrow.right"),
        ("Get fitter", "More energy, strength and stamina", "bolt.fill"),
    ]
    private let equipments: [(title: String, subtitle: String, icon: String)] = [
        ("Gym", "Full weights & machines", "building.2.fill"),
        ("Home with dumbbells", "Dumbbells & bench/mat", "house.fill"),
        ("Bodyweight only", "No gear needed", "figure.strengthtraining.traditional"),
    ]
    private let levels: [(title: String, subtitle: String, icon: String)] = [
        ("Beginner", "New or coming back", "leaf.fill"),
        ("Intermediate", "Training 6+ months", "flame.fill"),
        ("Advanced", "Consistent for 2+ years", "bolt.fill"),
    ]
    private let diets = ["No preference", "High protein", "Vegetarian", "Vegan", "Pescatarian", "Dairy-free", "Gluten-free"]

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                switch phase {
                case .form: form
                case .generating: generatingView
                case .review:
                    if let generated {
                        TrainPlanReviewView(plan: generated, clampNote: clampNote, painNote: Self.mentionsPain(answers.injuries), onSave: savePlan, onChangeAnswers: {
                            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { phase = .form }
                        })
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.font(.outfit(15, .semibold)).foregroundStyle(p.primary)
                }
            }
            .alert("Couldn't build that", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK") { errorText = nil }
            } message: { Text(errorText ?? "") }
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ScreenHeader(title: "Build your plan", subtitle: "Tell Omni how you like to train and eat. You can edit everything later.")

                VStack(alignment: .leading, spacing: 12) {
                    Text("Main goal").font(.sora(17, .bold)).foregroundStyle(p.text)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(goals, id: \.title) { g in
                            goalCard(g.title, g.subtitle, g.icon, selected: answers.goal == g.title) { answers.goal = g.title }
                        }
                    }
                }

                section("Experience level") {
                    VStack(spacing: 10) {
                        ForEach(levels, id: \.title) { l in
                            goalCard(l.title, l.subtitle, l.icon, selected: answers.experience == l.title) { answers.experience = l.title }
                        }
                    }
                }
                section("Days per week") {
                    chips([2, 3, 4, 5, 6].map(String.init), selected: [String(answers.daysPerWeek)]) { answers.daysPerWeek = Int($0.first ?? "3") ?? 3 }
                }
                section("Session length") {
                    chips([30, 45, 60, 75].map { "\($0) min" }, selected: ["\(answers.sessionMinutes) min"]) { answers.sessionMinutes = Int(($0.first ?? "45 min").filter { $0.isNumber }) ?? 45 }
                }
                section("Equipment") {
                    VStack(spacing: 10) {
                        ForEach(equipments, id: \.title) { e in
                            goalCard(e.title, e.subtitle, e.icon, selected: answers.equipment == e.title) { answers.equipment = e.title }
                        }
                    }
                }

                section("Injuries or limits (optional)") {
                    field("e.g. dodgy left knee, no overhead work", text: $answers.injuries)
                }

                section("Diet preference") {
                    FlowChips(options: diets, selected: answers.diet) { toggleDiet($0) }
                    Text("Tap to pick as many as you like.").font(.outfit(13)).foregroundStyle(p.muted)
                }

                section("Foods you dislike (optional)") {
                    field("e.g. mushrooms, olives", text: $answers.dislikes)
                }

                PrimaryButton(title: "✨ Generate my plan", icon: "sparkles") { generate() }
                    .padding(.top, 4)
                Text("Your plan arrives in under a minute. Nothing saves until you tap “Save my plan”.")
                    .font(.outfit(13)).foregroundStyle(p.muted).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 16)
            }
            .padding(20)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.sora(17, .bold)).foregroundStyle(p.text)
            content()
        }
        .riseIn(0.04)
    }

    private func goalCard(_ title: String, _ subtitle: String, _ icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.tap(); action() }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon).font(.system(size: 17, weight: .bold)).foregroundStyle(selected ? .white : p.primary)
                    Spacer()
                    if selected { Image(systemName: "checkmark.circle.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(selected ? .white : p.muted) }
                }
                Text(title).font(.sora(16, .bold)).foregroundStyle(selected ? .white : p.text)
                Text(subtitle).font(.outfit(13)).foregroundStyle(selected ? .white.opacity(0.85) : p.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { if selected { RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(p.gradient) } }
            .background(p.card, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(selected ? Color.clear : p.border, lineWidth: 1))
        }
        .buttonStyle(.bounce)
    }

    private func chips(_ options: [String], selected: [String], onChange: @escaping ([String]) -> Void) -> some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.self) { opt in
                Chip(title: opt, selected: selected.contains(opt)) { onChange([opt]) }
            }
        }
    }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text, axis: .vertical)
            .font(.outfit(16))
            .foregroundStyle(p.text)
            .padding(16)
            .background(p.card, in: .rect(cornerRadius: Radius.small, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.small, style: .continuous).strokeBorder(p.border, lineWidth: 1))
            .lineLimit(1...4)
    }

    private func toggleDiet(_ diet: String) {
        if diet == "No preference" { answers.diet = ["No preference"]; return }
        answers.diet.removeAll { $0 == "No preference" }
        if answers.diet.contains(diet) { answers.diet.removeAll { $0 == diet } } else { answers.diet.append(diet) }
        if answers.diet.isEmpty { answers.diet = ["No preference"] }
    }

    // MARK: Generating

    private var generatingView: some View {
        VStack(spacing: 28) {
            TrainGeneratingOrb()
            VStack(spacing: 8) {
                Text("Building your plan…").font(.sora(24, .heavy)).foregroundStyle(p.text)
                TrainRotatingStatus()
            }
            Text("Weaving your week, meals and targets together.").font(.outfit(15)).foregroundStyle(p.muted)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    static let painWords = ["pain", "hurt", "ache", "sore", "injured", "injury", "strain", "sprain", "tweaked", "tendon", "knee", "shoulder", "back pain", "wrist", "elbow", "ankle", "hip", "sciatica", "rehab", "physio"]

    static func mentionsPain(_ text: String) -> Bool {
        let t = text.lowercased()
        return painWords.contains { t.contains($0) }
    }

    private var aiPlansUsed: Int { max(store.data.usage.aiPlansLifetime ?? 0, store.data.plan?.isAI == true ? 1 : 0) }

    private func generate() {
        if !store.profile.isPremium && aiPlansUsed >= 1 {
            errorText = "Your free AI plan is used. Premium makes more, and you can always build a plan by hand."
            return
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { phase = .generating }
        let a = answers
        let ctx = store.aiUserContext
        Task {
            do {
                let system = """
                You are Omni's plan builder. Build a realistic, safe weekly training and meal plan.
                Return ONLY JSON with exactly this shape:
                {"days":[{"weekday":1,"title":"...","focus":"...","isRest":false,"exercises":[{"name":"...","sets":4,"reps":"8-10","restSeconds":90,"cue":"short coaching cue"}]}],"mealPlan":[{"weekday":1,"meals":[{"meal":"Breakfast","name":"...","serving":"...","calories":450,"protein":35,"carbs":40,"fat":15}]}],"targets":{"calories":2100,"protein":140,"carbs":200,"fat":65}}
                Rules: exactly 7 days, weekday 1=Monday ... 7=Sunday. Training days = requested days per week; the rest isRest=true with empty exercises. Session length around the requested minutes (3-6 exercises per training day). reps like "8-10" or "45s" for timed holds. Exercises MUST respect the equipment given and MUST avoid anything that stresses the stated injuries/limits; substitute safe alternatives. Meal plan: exactly 7 days, each with Breakfast, Lunch, Dinner and Snacks. Meals MUST respect diet preferences and avoid disliked foods. Targets should roughly match average meal calories and the user's profile. Use plain exercise names a beginner would recognise (e.g. "Bench Press", "Squat", "Plank").
                """
                let user = """
                \(ctx)
                Goal: \(a.goal). Experience: \(a.experience). Days per week: \(a.daysPerWeek). Session length: \(a.sessionMinutes) minutes. Equipment: \(a.equipment).
                Injuries or limits: \(a.injuries.isEmpty ? "none stated" : a.injuries).
                Diet preferences: \(a.diet.joined(separator: ", ")).
                Foods to avoid: \(a.dislikes.isEmpty ? "none stated" : a.dislikes).
                Weights in the user-facing plan are not needed; do not include weights.
                """
                let dto = try await AIClient.json(TrainAIPlanDTO.self, system: system, user: user)
                let plan = TrainAIConverter.convert(dto, answers: a)
                // Calories come from the AI, clamped by the safety floor; macros from the goal.
                let clamped = TargetMath.clampCalories(plan.targets?.calories ?? 2000, profile: store.profile)
                let kg = store.profile.weightKg
                let cal = min(clamped.value, TargetMath.maxCalories)
                var t: Targets
                if a.goal == "Recomp" || a.goal == "Build muscle" {
                    let protein = (kg * 1.9).rounded()
                    let fat = (cal * 0.27 / 9).rounded()
                    t = Targets(calories: cal, protein: protein, carbs: max(0, ((cal - protein * 4 - fat * 9) / 4).rounded()), fat: fat)
                } else {
                    let goal: Goal = a.goal == "Lose fat" ? .lose : .maintain
                    t = TargetMath.macros(calories: cal, kg: kg, goal: goal)
                    t.calories = cal
                }
                var fixed = plan
                fixed.targets = t
                await MainActor.run {
                    store.data.usage.aiPlansLifetime = (store.data.usage.aiPlansLifetime ?? 0) + 1
                    store.bumpUsage("aiPlan")
                }
                await MainActor.run {
                    generated = fixed
                    clampNote = clamped.note
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { phase = .review }
                }
            } catch {
                await MainActor.run {
                    errorText = error.localizedDescription
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { phase = .form }
                }
            }
        }
    }

    private func savePlan() {
        guard var plan = generated else { return }
        plan.isAI = true
        plan.answers = answers
        store.data.plan = plan
        if let t = plan.targets { store.profile.targets = t }
        Haptics.success()
        store.showToast("Your plan is saved. Let's train! 💪")
        dismiss()
    }
}

// Simple wrapping chips row
struct FlowChips: View {
    let options: [String]
    let selected: [String]
    var onToggle: (String) -> Void
    @State private var width: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Build rows greedily by approximate width.
            ForEach(Array(buildRows().enumerated()), id: \.offset) { _, r in
                HStack(spacing: 8) {
                    ForEach(r, id: \.self) { opt in Chip(title: opt, selected: selected.contains(opt)) { onToggle(opt) } }
                }
            }
        }
    }

    private func buildRows() -> [[String]] {
        var rows: [[String]] = [[]]
        var used: CGFloat = 0
        for o in options {
            let w = CGFloat(o.count) * 8 + 40
            if used + w > 340, !rows[rows.count - 1].isEmpty { rows.append([]); used = 0 }
            rows[rows.count - 1].append(o); used += w + 8
        }
        return rows
    }
}

// MARK: - Generating visuals

struct TrainGeneratingOrb: View {
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle().fill(p.glow.opacity(0.28)).frame(width: 190, height: 190).blur(radius: 24)
                .scaleEffect(pulse ? 1.18 : 0.9)
            Circle().fill(p.gradient).frame(width: 120, height: 120)
                .shadow(color: p.glow.opacity(0.9), radius: 30)
                .scaleEffect(pulse ? 1.06 : 0.97)
            Image(systemName: "sparkles").font(.system(size: 44, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: 200, height: 200)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

struct TrainRotatingStatus: View {
    @Environment(\.palette) private var p
    @State private var index = 0
    private let lines = [
        "Reading your answers…",
        "Building your training week…",
        "Picking exercises that fit your kit…",
        "Writing meals you'll actually eat…",
        "Balancing your daily targets…",
        "Double-checking everything is safe…",
    ]

    var body: some View {
        Text(lines[index % lines.count])
            .font(.outfit(16, .medium))
            .foregroundStyle(p.muted)
            .id(index)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(2.4))
                    withAnimation(.easeInOut(duration: 0.35)) { index += 1 }
                }
            }
    }
}

// MARK: - Converter

nonisolated enum TrainAIConverter {
    static func convert(_ dto: TrainAIPlanDTO, answers: PlanAnswers) -> WorkoutPlan {
        var daysByWeekday: [Int: PlanDay] = [:]
        for d in dto.days {
            let exs = d.exercises.map { PlanExercise(name: $0.name, sets: max(1, $0.sets), reps: $0.reps.isEmpty ? "8-12" : $0.reps, restSeconds: max(15, $0.restSeconds), cue: $0.cue ?? "", targetWeightKg: nil) }
            daysByWeekday[d.weekday] = PlanDay(weekday: d.weekday, title: d.title.isEmpty ? (d.isRest ? "Rest day" : "Workout") : d.title, focus: d.focus, isRest: d.isRest || exs.isEmpty, exercises: exs)
        }
        let days = (1...7).map { wd in
            daysByWeekday[wd] ?? PlanDay(weekday: wd, title: "Rest day", focus: "Recover and recharge", isRest: true, exercises: [])
        }
        var mealByWeekday: [Int: MealPlanDay] = [:]
        for md in dto.mealPlan {
            mealByWeekday[md.weekday] = MealPlanDay(weekday: md.weekday, meals: md.meals.map {
                PlannedMeal(meal: $0.meal, name: $0.name, serving: $0.serving, calories: $0.calories, protein: $0.protein, carbs: $0.carbs, fat: $0.fat)
            })
        }
        let mealPlan = (1...7).compactMap { mealByWeekday[$0] }
        let targets = Targets(calories: dto.targets.calories, protein: dto.targets.protein, carbs: dto.targets.carbs, fat: dto.targets.fat)
        return WorkoutPlan(isAI: true, answers: answers, days: days, mealPlan: mealPlan, targets: targets)
    }
}

// MARK: - Review screen

struct TrainPlanReviewView: View {
    @Environment(\.palette) private var p
    let plan: WorkoutPlan
    var clampNote: String?
    var painNote = false
    var onSave: () -> Void
    var onChangeAnswers: () -> Void

    @State private var expanded: Set<Int> = []
    @State private var mealWeekday: Int = TrainWeekday.today

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ScreenHeader(title: "Review your plan", subtitle: plan.isAI ? "Generated for your goal, kit and taste." : "Your week at a glance.")

                if let t = plan.targets {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack { Text("Daily targets").font(.sora(17, .bold)).foregroundStyle(p.text); Spacer(); AILabel().frame(width: 190) }
                            HStack(spacing: 18) {
                                targetStat("\(Int(t.calories).formatted())", "calories", p.primary)
                                targetStat("\(Int(t.protein))g", "protein", p.protein)
                                targetStat("\(Int(t.carbs))g", "carbs", p.carbs)
                                targetStat("\(Int(t.fat))g", "fat", p.fat)
                            }
                            if painNote {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "cross.case.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(p.warning)
                                    Text("If pain persists, check with a doctor or physio.").font(.outfit(13)).foregroundStyle(p.muted)
                                }
                            }
                            if let clampNote {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "shield.leaf.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(p.success)
                                    Text(clampNote).font(.outfit(13)).foregroundStyle(p.muted)
                                }
                            }
                        }
                    }
                    .riseIn(0.02)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Training week").font(.sora(17, .bold)).foregroundStyle(p.text)
                    ForEach(plan.days.sorted { $0.weekday < $1.weekday }) { day in
                        dayCard(day)
                    }
                }

                if !plan.mealPlan.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Meal plan").font(.sora(17, .bold)).foregroundStyle(p.text)
                        HStack(spacing: 6) {
                            ForEach(1...7, id: \.self) { wd in
                                Chip(title: TrainWeekday.shortName(wd), selected: mealWeekday == wd, compact: true) { mealWeekday = wd }
                            }
                        }
                        if let md = plan.mealPlan.first(where: { $0.weekday == mealWeekday }) {
                            GlassCard {
                                VStack(alignment: .leading, spacing: 14) {
                                    ForEach(md.meals) { meal in
                                        HStack(alignment: .top, spacing: 10) {
                                            Text(mealEmoji(meal.meal)).font(.system(size: 18))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(meal.meal).font(.outfit(12, .bold)).foregroundStyle(p.muted).textCase(.uppercase)
                                                Text(meal.name).font(.outfit(16, .semibold)).foregroundStyle(p.text)
                                                Text(meal.serving).font(.outfit(13)).foregroundStyle(p.muted)
                                            }
                                            Spacer()
                                            Text("\(Int(meal.calories)) cal").font(.sora(14, .bold)).foregroundStyle(p.text)
                                        }
                                    }
                                    let tot = md.meals.reduce(0) { $0 + $1.calories }
                                    Divider().background(p.border)
                                    Text("Day total ≈ \(Int(tot)) cal · P \(Int(md.meals.reduce(0){$0+$1.protein}))g · C \(Int(md.meals.reduce(0){$0+$1.carbs}))g · F \(Int(md.meals.reduce(0){$0+$1.fat}))g")
                                        .font(.outfit(13, .medium)).foregroundStyle(p.muted)
                                }
                            }
                        }
                        AILabel()
                    }
                }

                PrimaryButton(title: "Save my plan", icon: "checkmark") { onSave() }
                SecondaryButton(title: "Change answers", icon: "slider.horizontal.3") { onChangeAnswers() }
                Spacer(minLength: 16)
            }
            .padding(20)
        }
    }

    private func targetStat(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.sora(18, .heavy)).foregroundStyle(color)
            Text(label).font(.outfit(12)).foregroundStyle(p.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func mealEmoji(_ meal: String) -> String {
        switch meal.lowercased() {
        case _ where meal.lowercased().contains("break"): "🌅"
        case _ where meal.lowercased().contains("lunch"): "🥗"
        case _ where meal.lowercased().contains("dinner"): "🍽️"
        default: "🍎"
        }
    }

    private func dayCard(_ day: PlanDay) -> some View {
        let open = expanded.contains(day.weekday)
        return GlassCard(padding: 0) {
            VStack(spacing: 0) {
                Button {
                    Haptics.tap()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        if open { expanded.remove(day.weekday) } else { expanded.insert(day.weekday) }
                    }
                } label: {
                    HStack(spacing: 12) {
                        VStack {
                            Text(TrainWeekday.shortName(day.weekday)).font(.sora(13, .heavy)).foregroundStyle(.white)
                        }
                        .frame(width: 44, height: 44)
                        .background(day.isRest ? AnyShapeStyle(p.muted) : AnyShapeStyle(p.gradient), in: .rect(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(day.title).font(.outfit(16, .semibold)).foregroundStyle(p.text)
                            Text(day.isRest ? "Rest & recovery" : day.focus).font(.outfit(13)).foregroundStyle(p.muted)
                        }
                        Spacer()
                        Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(p.muted)
                    }
                    .padding(16)
                    .contentShape(.rect)
                }
                .buttonStyle(.bounce)
                if open {
                    VStack(alignment: .leading, spacing: 10) {
                        if day.exercises.isEmpty {
                            Text("A full rest day. Walk, stretch, sleep — growth happens here too.")
                                .font(.outfit(14)).foregroundStyle(p.muted)
                        } else {
                            ForEach(day.exercises) { ex in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "figure.strengthtraining.traditional").font(.system(size: 14, weight: .semibold)).foregroundStyle(p.primary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(ex.name).font(.outfit(15, .semibold)).foregroundStyle(p.text)
                                        Text("\(ex.sets) × \(ex.reps)\(ex.cue.isEmpty ? "" : " · \(ex.cue)")").font(.outfit(13)).foregroundStyle(p.muted)
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 16)
                }
            }
        }
        .riseIn(0.03)
    }
}

// MARK: - Build by hand

struct TrainManualBuildView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @State private var selected: Set<Int> = [1, 3, 5]
    @State private var draft: [Int: [PlanExercise]] = [:]
    @State private var pickingFor: Int? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ScreenHeader(title: "Build it by hand", subtitle: "Pick your training days, then add exercises. The rest of the week stays rest.")

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Training days").font(.sora(17, .bold)).foregroundStyle(p.text)
                        HStack(spacing: 6) {
                            ForEach(1...7, id: \.self) { wd in
                                Chip(title: TrainWeekday.shortName(wd), selected: selected.contains(wd), compact: true) {
                                    if selected.contains(wd) { selected.remove(wd) } else { selected.insert(wd) }
                                }
                            }
                        }
                    }

                    ForEach(selected.sorted(), id: \.self) { wd in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(TrainWeekday.fullName(wd)).font(.sora(16, .bold)).foregroundStyle(p.text)
                                Spacer()
                                Text("\((draft[wd] ?? []).count) \((draft[wd] ?? []).count == 1 ? "exercise" : "exercises")").font(.outfit(13)).foregroundStyle(p.muted)
                            }
                            let exs = draft[wd] ?? []
                            if exs.isEmpty {
                                Text("No exercises yet — tap below to add some.").font(.outfit(14)).foregroundStyle(p.muted)
                            } else {
                                GlassCard(padding: 6) {
                                    VStack(spacing: 0) {
                                        ForEach(Array(exs.enumerated()), id: \.element.id) { idx, ex in
                                            HStack {
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text(ex.name).font(.outfit(15, .semibold)).foregroundStyle(p.text)
                                                    Text("\(ex.sets) × \(ex.reps) · rest \(ex.restSeconds)s").font(.outfit(13)).foregroundStyle(p.muted)
                                                }
                                                Spacer()
                                                Button { removeExercise(weekday: wd, id: ex.id) } label: {
                                                    Image(systemName: "trash").font(.system(size: 14, weight: .semibold)).foregroundStyle(p.fat)
                                                }
                                                .buttonStyle(.bounce)
                                            }
                                            .padding(.horizontal, 12).padding(.vertical, 10)
                                            if idx < exs.count - 1 { Divider().background(p.border).padding(.leading, 12) }
                                        }
                                    }
                                }
                            }
                            SecondaryButton(title: "Add exercises", icon: "plus") { pickingFor = wd }
                        }
                        .riseIn(0.03)
                    }

                    if selected.isEmpty {
                        Text("Pick at least one training day to save a plan.").font(.outfit(14)).foregroundStyle(p.warning)
                    }

                    PrimaryButton(title: "Save my plan", icon: "checkmark", disabled: selected.isEmpty) { save() }
                    Spacer(minLength: 16)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 110)
            }
            .background { AuroraBackground() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.font(.outfit(15, .semibold)).foregroundStyle(p.primary)
                }
            }
            .sheet(isPresented: Binding(get: { pickingFor != nil }, set: { if !$0 { pickingFor = nil } })) {
                TrainExercisePickerView { def in
                    guard let wd = pickingFor else { return }
                    draft[wd, default: []].append(def.makePlanExercise())
                }
                .environment(store).environment(\.palette, store.palette)
            }
        }
    }

    private func removeExercise(weekday: Int, id: UUID) {
        draft[weekday]?.removeAll { $0.id == id }
    }

    private func save() {
        let days = (1...7).map { wd -> PlanDay in
            if selected.contains(wd) {
                let exs = draft[wd] ?? []
                return PlanDay(weekday: wd, title: TrainWeekday.fullName(wd) == "Monday" ? "Monday workout" : "\(TrainWeekday.fullName(wd)) workout", focus: "Your custom session", isRest: exs.isEmpty, exercises: exs)
            }
            return PlanDay(weekday: wd, title: "Rest day", focus: "Recover and recharge", isRest: true, exercises: [])
        }
        store.data.plan = WorkoutPlan(isAI: false, answers: nil, days: days, mealPlan: [], targets: nil)
        Haptics.success()
        store.showToast("Your plan is saved. Time to lift! 🏋️")
        dismiss()
    }
}

// MARK: - Day editor

struct TrainDayEditorView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    let weekday: Int
    @State private var editing = false
    @State private var showPicker = false
    @State private var swappingID: UUID?
    @State private var targetWeights: [UUID: String] = [:]

    private var dayIndex: Int? { store.data.plan?.days.firstIndex { $0.weekday == weekday } }
    private var day: PlanDay? { store.planDay(for: weekday) }

    var body: some View {
        NavigationStack {
            Group {
                if let day {
                    List {
                        Section {
                            VStack(alignment: .leading, spacing: 12) {
                                TextField("Day title", text: Binding(get: { day.title }, set: { v in update { $0.title = v } }))
                                    .font(.sora(18, .bold)).foregroundStyle(p.text)
                                TextField("Focus (e.g. Upper body)", text: Binding(get: { day.focus }, set: { v in update { $0.focus = v } }))
                                    .font(.outfit(15)).foregroundStyle(p.muted)
                                Toggle("Rest day", isOn: Binding(get: { day.isRest }, set: { v in update { $0.isRest = v } }))
                                    .font(.outfit(16, .medium)).foregroundStyle(p.text).tint(p.primary)
                                if day.isRest {
                                    Text("Rest days skip the workout but stay in your week.").font(.outfit(13)).foregroundStyle(p.muted)
                                }
                            }
                            .padding(8)
                            .listRowBackground(p.card)
                        }

                        Section {
                            if day.exercises.isEmpty {
                                Text("No exercises yet. Add your first one below.")
                                    .font(.outfit(15)).foregroundStyle(p.muted).padding(8).listRowBackground(p.card)
                            }
                            ForEach(day.exercises) { ex in
                                exerciseRow(ex, day: day)
                                    .listRowBackground(p.card)
                            }
                            .onMove { from, to in move(from: from, to: to) }
                            .onDelete { offsets in remove(offsets) }
                        } header: {
                            Text("Exercises").font(.outfit(13, .bold)).foregroundStyle(p.muted)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background { AuroraBackground() }
                    .environment(\.editMode, Binding<EditMode>(get: { editing ? .active : .inactive }, set: { editing = $0 == .active }))
                } else {
                    Text("This day isn't in your plan yet.").font(.outfit(15)).foregroundStyle(p.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background { AuroraBackground() }
                }
            }
            .navigationTitle(TrainWeekday.fullName(weekday))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.font(.outfit(15, .bold)).foregroundStyle(p.primary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(editing ? "Done" : "Edit") { withAnimation { editing.toggle() } }
                        .font(.outfit(15, .semibold)).foregroundStyle(p.primary)
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        Haptics.tap()
                        if (day?.exercises.count ?? 0) >= 20 { store.showToast("A day can have up to 20 exercises."); return }
                        swappingID = nil; showPicker = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus.circle.fill")
                            Text("Add exercise").font(.outfit(16, .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20).frame(height: 48)
                        .background(p.gradient, in: .capsule)
                    }
                    .buttonStyle(.bounce)
                }
            }
            .sheet(isPresented: $showPicker, onDismiss: { swappingID = nil }) {
                TrainExercisePickerView { def in
                    if let sid = swappingID {
                        updateExercise(id: sid) { $0.name = def.name; $0.cue = ""; $0.targetWeightKg = nil }
                        targetWeights[sid] = nil
                    } else {
                        update { $0.exercises.append(def.makePlanExercise()); $0.isRest = false }
                    }
                }
                .environment(store).environment(\.palette, store.palette)
            }
        }
    }

    private func exerciseRow(_ ex: PlanExercise, day: PlanDay) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("Exercise name", text: Binding(get: { ex.name }, set: { name in updateExercise(id: ex.id) { $0.name = name } }))
                    .font(.outfit(17, .semibold)).foregroundStyle(p.text)
                Spacer()
                Text("\(ex.sets) × \(ex.reps)").font(.sora(14, .bold)).foregroundStyle(p.primary)
            }

            HStack(spacing: 8) {
                let idx = day.exercises.firstIndex(where: { $0.id == ex.id }) ?? 0
                Button { Haptics.tap(); swappingID = ex.id; showPicker = true } label: {
                    Label("Swap", systemImage: "arrow.triangle.2.circlepath").font(.outfit(13, .semibold))
                }.buttonStyle(.bordered).tint(p.primary)
                Button { Haptics.tap(); withAnimation { move(from: IndexSet(integer: idx), to: idx - 1) } } label: {
                    Image(systemName: "arrow.up")
                }.buttonStyle(.bordered).tint(p.primary).disabled(idx == 0)
                .accessibilityLabel("Move \(ex.name) up")
                Button { Haptics.tap(); withAnimation { move(from: IndexSet(integer: idx), to: idx + 2) } } label: {
                    Image(systemName: "arrow.down")
                }.buttonStyle(.bordered).tint(p.primary).disabled(idx >= day.exercises.count - 1)
                .accessibilityLabel("Move \(ex.name) down")
                Spacer()
            }

            HStack(spacing: 16) {
                Stepper("Sets: \(ex.sets)", value: Binding(get: { ex.sets }, set: { v in updateExercise(id: ex.id) { $0.sets = min(20, max(1, v)) } }), in: 1...20)
                    .font(.outfit(15)).foregroundStyle(p.text)
                Spacer()
            }

            HStack(spacing: 12) {
                labeledField("Reps", text: Binding(get: { ex.reps }, set: { v in updateExercise(id: ex.id) { $0.reps = String(v.prefix(40)) } }), keyboard: .default, width: 110, unit: nil)
                labeledField("Rest (s)", text: Binding(get: { String(ex.restSeconds) }, set: { v in updateExercise(id: ex.id) { $0.restSeconds = min(600, Int(v.filter{$0.isNumber}) ?? 90) } }), keyboard: .numberPad, width: 90, unit: nil)
                labeledField("Target \(UnitFormat.weightUnit(store.units))", text: targetWeightBinding(ex), keyboard: .decimalPad, width: 110, unit: UnitFormat.weightUnit(store.units))
            }

            TextField("Coaching cue (optional)", text: Binding(get: { ex.cue }, set: { v in updateExercise(id: ex.id) { $0.cue = v } }))
                .font(.outfit(14)).foregroundStyle(p.muted)
        }
        .padding(.vertical, 6)
    }

    private func labeledField(_ label: String, text: Binding<String>, keyboard: UIKeyboardType, width: CGFloat, unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.outfit(12, .bold)).foregroundStyle(p.muted)
            HStack(spacing: 4) {
                TextField("", text: text)
                    .font(.sora(16, .semibold)).foregroundStyle(p.text)
                    .keyboardType(keyboard)
                    .frame(maxWidth: .infinity)
                if let unit { Text(unit).font(.outfit(13)).foregroundStyle(p.muted) }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(p.background, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.border, lineWidth: 1))
        }
        .frame(width: width)
    }

    private func targetWeightBinding(_ ex: PlanExercise) -> Binding<String> {
        Binding(
            get: {
                if let s = targetWeights[ex.id] { return s }
                if let kg = ex.targetWeightKg { return TrainFormat.trim(UnitFormat.weightValue(kg, store.units)) }
                return ""
            },
            set: { v in
                targetWeights[ex.id] = v
                let val = Double(v.replacingOccurrences(of: ",", with: "."))
                updateExercise(id: ex.id) { $0.targetWeightKg = (val ?? 0) > 0 ? UnitFormat.kg(from: min(val ?? 0, 2000), store.units) : nil }
            }
        )
    }

    private func update(_ mutate: (inout PlanDay) -> Void) {
        guard let idx = dayIndex, var d = store.data.plan?.days[idx] else { return }
        mutate(&d)
        store.data.plan?.days[idx] = d
    }

    private func updateExercise(id: UUID, _ mutate: (inout PlanExercise) -> Void) {
        update { d in
            guard let i = d.exercises.firstIndex(where: { $0.id == id }) else { return }
            mutate(&d.exercises[i])
        }
    }

    private func move(from: IndexSet, to: Int) {
        update { $0.exercises.move(fromOffsets: from, toOffset: to) }
    }

    private func remove(_ offsets: IndexSet) {
        update { $0.exercises.remove(atOffsets: offsets) }
    }
}


// MARK: - Coach plan edit (Premium)

nonisolated struct TrainCoachDaysDTO: Decodable, Sendable { let days: [TrainAIPlanDTO.Day] }

struct TrainCoachChangeView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var request = ""
    @State private var busy = false
    @State private var errorText: String?

    var body: some View {
        OmniSheet(title: "Ask your coach") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Tell your coach what to change. For example: swap squats for leg press, or make Friday shorter.")
                    .font(.outfit(15)).foregroundStyle(p.muted)
                TextField("What should change?", text: $request, axis: .vertical)
                    .lineLimit(3...6)
                    .font(.outfit(16)).foregroundStyle(p.text)
                    .padding(14)
                    .background(p.card, in: .rect(cornerRadius: 16, style: .continuous))
                if let errorText { Text(errorText).font(.outfit(14)).foregroundStyle(p.fat) }
                PrimaryButton(title: busy ? "Updating…" : "Update my plan", isLoading: busy, disabled: request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { apply() }
            }
        }
    }

    private func apply() {
        guard let plan = store.data.plan else { return }
        busy = true; errorText = nil
        let current = plan.days.map { d in
            "\(TrainWeekday.fullName(d.weekday)): \(d.isRest ? "Rest" : d.title) — " + d.exercises.map { "\($0.name) \($0.sets)x\($0.reps) rest \($0.restSeconds)s" }.joined(separator: "; ")
        }.joined(separator: "\n")
        let system = "You edit a weekly workout plan. Apply the person's request and return the full updated week as JSON with all 7 days (weekday 1=Mon..7=Sun). Keep everything they did not ask to change."
        let user = "Current plan:\n\(current)\n\nRequest: \(request)"
        Task {
            do {
                let dto = try await AIClient.json(TrainCoachDaysDTO.self, system: system, user: user)
                let full = TrainAIPlanDTO(days: dto.days, mealPlan: [], targets: .init(calories: 0, protein: 0, carbs: 0, fat: 0))
                let fresh = TrainAIConverter.convert(full, answers: plan.answers ?? PlanAnswers())
                await MainActor.run {
                    store.data.plan?.days = fresh.days
                    Haptics.success(); store.showToast("Plan updated"); busy = false; dismiss()
                }
            } catch {
                await MainActor.run { busy = false; errorText = "We couldn't update your plan. Please try again." }
            }
        }
    }
}
