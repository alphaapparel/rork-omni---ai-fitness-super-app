import SwiftUI

// MARK: - Session model

struct TrainSessionRequest: Identifiable {
    let id = UUID()
    var title: String
    var focus: String
    var planDay: PlanDay?
    var exercises: [PlanExercise]
    var isEmptyWorkout: Bool = false
}

private struct TrainSetRow: Identifiable {
    let id = UUID()
    var weightText: String = ""
    var repsText: String = ""
    var secondsText: String = ""
    var done: Bool = false
    var justDone: Bool = false
}

private struct TrainSessionExercise: Identifiable {
    let id = UUID()
    var name: String
    var targetSets: Int
    var targetReps: String
    var restSeconds: Int
    var timed: Bool
    var suggestion: TrainOverload?
    var sets: [TrainSetRow]
}

private struct TrainFinishResult {
    var durationSeconds: Int
    var volumeKg: Double
    var setsDone: Int
    var newPBs: [(name: String, bestKg: Double, reps: Int)]
    var rankUps: [(lift: RankedLift, tier: RankTier)]
    var log: WorkoutLog
}

// MARK: - Session view

struct TrainSessionView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let request: TrainSessionRequest

    @State private var exercises: [TrainSessionExercise] = []
    @State private var startedAt: Date = .now
    @State private var finishResult: TrainFinishResult? = nil
    @State private var showDiscardConfirm = false
    @State private var showAddExercise = false

    // Rest timer
    @State private var restRemaining: Int = 0
    @State private var restTotal: Int = 1
    @State private var restExerciseName: String? = nil

    var body: some View {
        ZStack {
            AuroraBackground()
            if let finishResult {
                TrainFinishView(result: finishResult) { dismiss() }
            } else {
                sessionContent
            }
            if restRemaining > 0, finishResult == nil {
                VStack {
                    Spacer()
                    restTimerCard
                        .padding(.horizontal, 20).padding(.bottom, 18)
                }
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear { if exercises.isEmpty { buildInitialExercises() } }
        .task(id: restRemaining > 0) {
            while restRemaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                if restRemaining > 0 {
                    restRemaining -= 1
                    if restRemaining == 0 { Haptics.success() }
                }
            }
        }
        .confirmationDialog("Discard this workout?", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { dismiss() }
            Button("Keep training", role: .cancel) {}
        } message: {
            Text("Nothing will be saved. Your plan stays exactly as it is.")
        }
        .sheet(isPresented: $showAddExercise) {
            TrainExercisePickerView { def in addExercise(def) }
                .environment(store).environment(\.palette, store.palette)
        }
    }

    private var sessionContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if exercises.isEmpty {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Empty workout").font(.sora(20, .heavy)).foregroundStyle(p.text)
                            Text("Start from a blank slate — add any exercises from the library and log freely. Nothing is prefilled, no pressure.")
                                .font(.outfit(15)).foregroundStyle(p.muted)
                            SecondaryButton(title: "Add an exercise", icon: "plus") { showAddExercise = true }
                        }
                    }
                } else {
                    ForEach($exercises) { $ex in
                        exerciseCard($ex)
                    }
                    SecondaryButton(title: "Add exercise", icon: "plus") { showAddExercise = true }
                }

                PrimaryButton(title: "Finish workout", icon: "flag.checkered", disabled: doneCount == 0) { finishWorkout() }
                if doneCount == 0 {
                    Text("Complete at least one set to finish and save.").font(.outfit(13)).foregroundStyle(p.muted)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                Button(role: .destructive) {
                    Haptics.warning(); showDiscardConfirm = true
                } label: {
                    Text("Discard workout").font(.outfit(15, .semibold)).foregroundStyle(p.fat)
                }
                .buttonStyle(.bounce)
                .frame(maxWidth: .infinity)
                Spacer(minLength: 90)
            }
            .padding(20)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(request.title.isEmpty ? "Workout" : request.title)
                        .font(.sora(28, .heavy)).foregroundStyle(p.text).lineLimit(2)
                    if !request.focus.isEmpty {
                        Text(request.focus).font(.outfit(15)).foregroundStyle(p.muted)
                    }
                }
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(OmniStore.clockLabel(max(0, Int(ctx.date.timeIntervalSince(startedAt)))))
                            .font(.sora(22, .heavy)).foregroundStyle(p.text).monospacedDigit()
                        Text("elapsed").font(.outfit(12)).foregroundStyle(p.muted)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(p.card, in: .capsule)
                    .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
                }
            }
            HStack(spacing: 10) {
                statChip(icon: "checkmark.circle.fill", text: "\(doneCount) sets done")
                Spacer()
                statChip(icon: "dumbbell.fill", text: "\(exercises.count) \(exercises.count == 1 ? "exercise" : "exercises")")
            }
            if let note = overloadBannerText {
                Text(note).font(.outfit(13)).foregroundStyle(p.muted)
            }
        }
        .riseIn(0)
    }

    private func statChip(icon: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(p.primary)
            Text(text).font(.outfit(14, .semibold)).foregroundStyle(p.text)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(p.card, in: .capsule)
        .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
    }

    private var doneCount: Int { exercises.flatMap(\.sets).filter(\.done).count }
    private var overloadBannerText: String? {
        let n = exercises.filter { $0.suggestion != nil }.count
        return n > 0 ? "\(n) exercise\(n == 1 ? "" : "s") ready for a small jump today — you earned it last time." : nil
    }

    // MARK: Exercise card

    private func exerciseCard(_ ex: Binding<TrainSessionExercise>) -> some View {
        GlassCard(padding: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ex.wrappedValue.name).font(.sora(18, .heavy)).foregroundStyle(p.text)
                        Text("Target \(ex.wrappedValue.targetSets) × \(ex.wrappedValue.targetReps) · rest \(ex.wrappedValue.restSeconds)s")
                            .font(.outfit(13)).foregroundStyle(p.muted)
                    }
                    Spacer()
                    let done = ex.wrappedValue.sets.filter(\.done).count
                    Text("\(done)/\(ex.wrappedValue.sets.count)").font(.sora(14, .bold)).foregroundStyle(done == ex.wrappedValue.sets.count && done > 0 ? p.success : p.muted)
                }
                .padding(.horizontal, 18).padding(.top, 16)

                if let sug = ex.wrappedValue.suggestion {
                    HStack(spacing: 10) {
                        Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: 14, weight: .bold)).foregroundStyle(p.primary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Try \(sug.label) today").font(.outfit(14, .bold)).foregroundStyle(p.text)
                            Text(sug.detail).font(.outfit(12)).foregroundStyle(p.muted)
                        }
                        Spacer()
                        Button("Apply") {
                            Haptics.medium()
                            applySuggestion(to: ex)
                        }
                        .font(.outfit(13, .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(p.gradient, in: .capsule)
                        .buttonStyle(.bounce)
                    }
                    .padding(12)
                    .background(p.primary.opacity(p.isNight ? 0.16 : 0.10), in: .rect(cornerRadius: 16, style: .continuous))
                    .padding(.horizontal, 18)
                }

                if ex.wrappedValue.timed {
                    HStack(spacing: 12) {
                        columnLabel("SET")
                        columnLabel("SECONDS")
                        Spacer().frame(width: 44)
                    }
                    .padding(.horizontal, 18)
                    ForEach(Array(ex.wrappedValue.sets.enumerated()), id: \.element.id) { idx, _ in
                        setRowTimed(ex, index: idx)
                    }
                } else {
                    HStack(spacing: 12) {
                        columnLabel("SET")
                        columnLabel("WEIGHT (\(UnitFormat.weightUnit(store.units)))")
                        columnLabel("REPS")
                        Spacer().frame(width: 44)
                    }
                    .padding(.horizontal, 18)
                    ForEach(Array(ex.wrappedValue.sets.enumerated()), id: \.element.id) { idx, _ in
                        setRow(ex, index: idx)
                    }
                }

                Button {
                    Haptics.tap()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        ex.wrappedValue.sets.append(prefillNextSet(from: ex.wrappedValue, afterIndex: ex.wrappedValue.sets.count - 1))
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus").font(.system(size: 13, weight: .bold))
                        Text("Add set").font(.outfit(14, .semibold))
                    }
                    .foregroundStyle(p.primary)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(p.card, in: .capsule)
                    .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
                }
                .buttonStyle(.bounce)
                .padding(.horizontal, 18).padding(.bottom, 16)
            }
        }
        .riseIn(0.04)
    }

    private func columnLabel(_ t: String) -> some View {
        Text(t).font(.outfit(11, .bold)).foregroundStyle(p.muted).frame(width: t == "SET" ? 34 : 92, alignment: .leading)
    }

    private func setRow(_ ex: Binding<TrainSessionExercise>, index: Int) -> some View {
        let set = ex.wrappedValue.sets[index]
        return HStack(spacing: 12) {
            Text("\(index + 1)").font(.sora(15, .heavy))
                .foregroundStyle(set.done ? .white : p.text)
                .frame(width: 34, height: 34)
                .background(set.done ? p.success : p.card, in: .circle)
                .overlay(Circle().strokeBorder(set.done ? Color.clear : p.border, lineWidth: 1))
            field(text: weightBinding(ex, index), placeholder: "0", keyboard: .decimalPad, done: set.done)
                .frame(width: 92)
            field(text: repsBinding(ex, index), placeholder: "0", keyboard: .numberPad, done: set.done)
                .frame(width: 92)
            Spacer()
            checkButton(done: set.done) { toggleSet(ex, index: index) }
        }
        .padding(.horizontal, 18)
        .opacity(set.done ? 0.75 : 1)
        .scaleEffect(set.justDone && !reduceMotion ? 1.02 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.6), value: set.justDone)
    }

    private func setRowTimed(_ ex: Binding<TrainSessionExercise>, index: Int) -> some View {
        let set = ex.wrappedValue.sets[index]
        return HStack(spacing: 12) {
            Text("\(index + 1)").font(.sora(15, .heavy))
                .foregroundStyle(set.done ? .white : p.text)
                .frame(width: 34, height: 34)
                .background(set.done ? p.success : p.card, in: .circle)
                .overlay(Circle().strokeBorder(set.done ? Color.clear : p.border, lineWidth: 1))
            field(text: secondsBinding(ex, index), placeholder: "0", keyboard: .numberPad, done: set.done)
                .frame(width: 92)
            Spacer()
            checkButton(done: set.done) { toggleSet(ex, index: index) }
        }
        .padding(.horizontal, 18)
        .opacity(set.done ? 0.75 : 1)
    }

    private func weightBinding(_ ex: Binding<TrainSessionExercise>, _ index: Int) -> Binding<String> {
        Binding(get: { ex.wrappedValue.sets[index].weightText }, set: { ex.wrappedValue.sets[index].weightText = $0 })
    }

    private func repsBinding(_ ex: Binding<TrainSessionExercise>, _ index: Int) -> Binding<String> {
        Binding(get: { ex.wrappedValue.sets[index].repsText }, set: { ex.wrappedValue.sets[index].repsText = $0 })
    }

    private func secondsBinding(_ ex: Binding<TrainSessionExercise>, _ index: Int) -> Binding<String> {
        Binding(get: { ex.wrappedValue.sets[index].secondsText }, set: { ex.wrappedValue.sets[index].secondsText = $0 })
    }

    private func field(text: Binding<String>, placeholder: String, keyboard: UIKeyboardType, done: Bool) -> some View {
        TextField(placeholder, text: text)
            .font(.sora(16, .semibold)).foregroundStyle(done ? p.muted : p.text)
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .padding(.vertical, 10)
            .background(p.background, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(done ? p.success.opacity(0.5) : p.border, lineWidth: 1))
            .disabled(done)
    }

    private func checkButton(done: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: done ? "checkmark" : "checkmark")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(done ? .white : p.muted)
                .frame(width: 44, height: 44)
                .background(done ? p.success : p.card, in: .circle)
                .overlay(Circle().strokeBorder(done ? Color.clear : p.border, lineWidth: 1))
                .shadow(color: done ? p.success.opacity(0.5) : .clear, radius: done ? 10 : 0)
                .scaleEffect(done ? 1.08 : 1)
        }
        .buttonStyle(BounceStyle(scale: 0.85))
        .accessibilityLabel(done ? "Undo set" : "Complete set")
    }

    // MARK: Rest timer

    private var restTimerCard: some View {
        GlassCard(padding: 14) {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(p.border, lineWidth: 6).frame(width: 64, height: 64)
                    Circle()
                        .trim(from: 0, to: restTotal > 0 ? Double(restRemaining) / Double(restTotal) : 0)
                        .stroke(p.gradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 64, height: 64)
                    Text("\(restRemaining)s").font(.sora(13, .heavy)).foregroundStyle(p.text)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rest").font(.sora(17, .bold)).foregroundStyle(p.text)
                    Text(restExerciseName.map { "After \($0). Breathe, sip, shake it out." } ?? "Breathe and reset.")
                        .font(.outfit(13)).foregroundStyle(p.muted).lineLimit(2)
                }
                Spacer()
                Button("+15s") {
                    Haptics.tap(); restRemaining += 15; restTotal += 15
                }
                .font(.outfit(14, .bold)).foregroundStyle(p.primary)
                .buttonStyle(.bounce)
                Button("Skip") {
                    Haptics.medium()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { restRemaining = 0 }
                }
                .font(.outfit(14, .bold)).foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(p.gradient, in: .capsule)
                .buttonStyle(.bounce)
            }
        }
        .shadow(color: p.glow.opacity(p.glowOpacity), radius: 20)
    }

    // MARK: Logic

    private func buildInitialExercises() {
        startedAt = .now
        exercises = request.exercises.map { makeSessionExercise(from: $0) }
    }

    private func makeSessionExercise(from plan: PlanExercise) -> TrainSessionExercise {
        let timed = TrainReps.parse(plan.reps).timed || (TrainLibrary.def(for: plan.name)?.timed ?? false)
        let last = store.lastLoggedExercise(named: plan.name)
        let suggestion = last.flatMap { TrainOverload.suggestion(last: $0, units: store.units) }
        var rows: [TrainSetRow] = []
        let count = max(1, plan.sets)
        for i in 0..<count {
            var row = TrainSetRow()
            if let last, i < last.sets.count {
                let s = last.sets[i]
                if timed {
                    row.secondsText = s.seconds.map(String.init) ?? String(TrainReps.targetSeconds(plan.reps))
                } else {
                    row.weightText = s.weightKg > 0 ? TrainFormat.trim(UnitFormat.weightValue(s.weightKg, store.units)) : (plan.targetWeightKg.map { TrainFormat.trim(UnitFormat.weightValue($0, store.units)) } ?? "")
                    row.repsText = String(s.reps)
                }
            } else if let lastSet = last?.sets.last {
                if timed { row.secondsText = lastSet.seconds.map(String.init) ?? String(TrainReps.targetSeconds(plan.reps)) }
                else {
                    row.weightText = lastSet.weightKg > 0 ? TrainFormat.trim(UnitFormat.weightValue(lastSet.weightKg, store.units)) : ""
                    row.repsText = String(lastSet.reps)
                }
            } else {
                if timed { row.secondsText = String(TrainReps.targetSeconds(plan.reps)) }
                else {
                    row.weightText = plan.targetWeightKg.map { TrainFormat.trim(UnitFormat.weightValue($0, store.units)) } ?? ""
                    row.repsText = timed ? "" : String(TrainReps.targetRepsUpper(plan.reps) > 0 ? TrainReps.parse(plan.reps).min : 10)
                }
            }
            if row.repsText.isEmpty && !timed { row.repsText = String(max(1, TrainReps.parse(plan.reps).min)) }
            rows.append(row)
        }
        return TrainSessionExercise(name: plan.name, targetSets: plan.sets, targetReps: plan.reps, restSeconds: plan.restSeconds, timed: timed, suggestion: suggestion, sets: rows)
    }

    private func prefillNextSet(from ex: TrainSessionExercise, afterIndex: Int) -> TrainSetRow {
        var row = TrainSetRow()
        let source = (afterIndex >= 0 && afterIndex < ex.sets.count) ? ex.sets[afterIndex] : ex.sets.last
        if let source {
            row.weightText = source.weightText
            row.repsText = source.repsText
            row.secondsText = source.secondsText
        }
        return row
    }

    private func addExercise(_ def: TrainExerciseDef) {
        let plan = def.makePlanExercise()
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
            exercises.append(makeSessionExercise(from: plan))
        }
        Haptics.medium()
    }

    private func applySuggestion(to ex: Binding<TrainSessionExercise>) {
        guard let sug = ex.wrappedValue.suggestion else { return }
        for i in ex.wrappedValue.sets.indices where !ex.wrappedValue.sets[i].done {
            if sug.addSeconds > 0 {
                let cur = Int(ex.wrappedValue.sets[i].secondsText) ?? TrainReps.targetSeconds(ex.wrappedValue.targetReps)
                ex.wrappedValue.sets[i].secondsText = String(cur + sug.addSeconds)
            } else if sug.addReps > 0 {
                let cur = Int(ex.wrappedValue.sets[i].repsText) ?? TrainReps.parse(ex.wrappedValue.targetReps).min
                ex.wrappedValue.sets[i].repsText = String(cur + sug.addReps)
            } else if sug.addKg > 0 {
                let curText = ex.wrappedValue.sets[i].weightText.replacingOccurrences(of: ",", with: ".")
                let curVal = Double(curText) ?? 0
                let curKg = UnitFormat.kg(from: curVal, store.units)
                let newKg = curKg + sug.addKg
                ex.wrappedValue.sets[i].weightText = TrainFormat.trim(UnitFormat.weightValue(newKg, store.units))
            }
        }
        ex.wrappedValue.suggestion = nil
    }

    private func toggleSet(_ ex: Binding<TrainSessionExercise>, index: Int) {
        guard ex.wrappedValue.sets.indices.contains(index) else { return }
        let becomingDone = !ex.wrappedValue.sets[index].done
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.65)) {
            ex.wrappedValue.sets[index].done = becomingDone
            ex.wrappedValue.sets[index].justDone = becomingDone
        }
        if becomingDone {
            Haptics.success()
            let rest = ex.wrappedValue.restSeconds
            if rest > 0 {
                restTotal = rest
                restRemaining = rest
                restExerciseName = ex.wrappedValue.name
            }
            if ex.wrappedValue.sets.allSatisfy(\.done) { Haptics.medium() }
        } else {
            Haptics.tap()
            restRemaining = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { ex.wrappedValue.sets[index].justDone = false }
    }

    private func finishWorkout() {
        let duration = max(1, Int(Date.now.timeIntervalSince(startedAt)))
        // Build log with done sets only.
        var logged: [LoggedExercise] = []
        for ex in exercises {
            var sets: [LoggedSet] = []
            for s in ex.sets where s.done {
                if ex.timed {
                    sets.append(LoggedSet(reps: 0, weightKg: 0, seconds: Int(s.secondsText) ?? 0, done: true))
                } else {
                    let wVal = Double(s.weightText.replacingOccurrences(of: ",", with: ".")) ?? 0
                    sets.append(LoggedSet(reps: Int(s.repsText) ?? 0, weightKg: UnitFormat.kg(from: wVal, store.units), seconds: nil, done: true))
                }
            }
            if !sets.isEmpty {
                logged.append(LoggedExercise(name: ex.name, targetSets: ex.targetSets, targetReps: ex.targetReps, restSeconds: ex.restSeconds, sets: sets))
            }
        }
        guard !logged.isEmpty else { return }

        // Before-state for PBs and ranks.
        let prevBests: [String: Double] = Dictionary(uniqueKeysWithValues: store.personalBests.map { ($0.name.lowercased(), $0.bestKg) })
        let beforeRanks: [RankedLift: RankTier] = Dictionary(uniqueKeysWithValues: StrengthRanks.lifts(store: store).map { ($0.lift, $0.tier) })

        let log = WorkoutLog(date: .now, day: DayKey.today, title: request.title.isEmpty ? "Workout" : request.title, durationSeconds: duration, exercises: logged)

        // New PBs in this log.
        var newPBs: [(name: String, bestKg: Double, reps: Int)] = []
        for ex in logged {
            var bestKg = 0.0; var bestReps = 0
            for s in ex.sets where s.weightKg > 0 && s.seconds == nil {
                let v = StrengthRanks.oneRepMax(weightKg: s.weightKg, reps: s.reps)
                if v > bestKg { bestKg = v; bestReps = s.reps }
            }
            guard bestKg > 0, let prev = prevBests[ex.name.lowercased()], bestKg > prev else { continue }
            newPBs.append((name: ex.name, bestKg: bestKg, reps: bestReps))
        }

        // Rank-ups: compute with the would-be workout list.
        let afterBests = StrengthRanks.bests(store.data.workouts + [log])
        var rankUps: [(lift: RankedLift, tier: RankTier)] = []
        for lift in RankedLift.allCases {
            guard let b = afterBests[lift] else { continue }
            let after = StrengthRanks.rank(lift: lift, best: b, bodyweightKg: store.profile.weightKg, sex: store.profile.sex).tier
            let before = beforeRanks[lift] ?? .iron
            let hadBefore = beforeRanks[lift] != nil
            if hadBefore && after.rawValue > before.rawValue {
                rankUps.append((lift: lift, tier: after))
            } else if !hadBefore && after.rawValue > 0 {
                // First ranked lift landing above Iron still counts as a pop-worthy moment only if Bronze+.
                rankUps.append((lift: lift, tier: after))
            }
        }

        store.data.workouts.append(log)
        store.evaluateBadges()
        Haptics.success()

        let result = TrainFinishResult(
            durationSeconds: duration,
            volumeKg: OmniStore.volumeKg(of: log),
            setsDone: OmniStore.doneSets(of: log),
            newPBs: newPBs,
            rankUps: rankUps,
            log: log
        )
        withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { finishResult = result }
        if !rankUps.isEmpty { Haptics.success() }
    }
}

// MARK: - Finish screen

private struct TrainFinishView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let result: TrainFinishResult
    var onClose: () -> Void

    @State private var popped = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Workout complete 🎉").font(.sora(30, .heavy)).foregroundStyle(p.text)
                    Text("Saved to your history. Here's how it stacked up.")
                        .font(.outfit(15)).foregroundStyle(p.muted)
                }

                if !result.rankUps.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "trophy.fill").font(.system(size: 34, weight: .bold)).foregroundStyle(RankColors.gold)
                            .shadow(color: RankColors.gold.opacity(0.6), radius: 16)
                        ForEach(result.rankUps, id: \.lift.rawValue) { up in
                            VStack(spacing: 8) {
                                Text("Rank up!").font(.sora(13, .heavy)).foregroundStyle(p.muted).textCase(.uppercase).tracking(1.4)
                                Text("\(up.lift.title) is now \(up.tier.title)")
                                    .font(.sora(24, .heavy)).foregroundStyle(up.tier.color)
                                    .multilineTextAlignment(.center)
                                RankPill(tier: up.tier)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(22)
                    .background(p.card, in: .rect(cornerRadius: Radius.card, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(result.rankUps.first?.tier.color.opacity(0.55) ?? p.border, lineWidth: 1.5))
                    .shadow(color: (result.rankUps.first?.tier.color ?? p.glow).opacity(p.isNight ? 0.4 : 0.2), radius: 18)
                    .scaleEffect(popped || reduceMotion ? 1 : 0.6)
                    .opacity(popped || reduceMotion ? 1 : 0)
                    .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.55).delay(0.15), value: popped)
                    .onAppear { popped = true }
                }

                GlassCard {
                    VStack(spacing: 16) {
                        HStack(spacing: 16) {
                            finishStat(OmniStore.durationLabel(result.durationSeconds), "duration", "timer")
                            finishStat("\(result.setsDone)", "sets done", "checkmark.circle.fill")
                            finishStat(UnitFormat.weight(result.volumeKg, store.units, decimals: 0), "volume", "scalemass.fill")
                        }
                        Text("\(result.log.exercises.count) exercises · \(result.log.title)")
                            .font(.outfit(14)).foregroundStyle(p.muted)
                    }
                }
                .riseIn(0.05)

                if !result.newPBs.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("New personal bests").font(.sora(18, .heavy)).foregroundStyle(p.text)
                        ForEach(result.newPBs, id: \.name) { pb in
                            GlassCard(padding: 14) {
                                HStack(spacing: 12) {
                                    Image(systemName: "medal.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(RankColors.gold)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(pb.name).font(.outfit(16, .semibold)).foregroundStyle(p.text)
                                        Text("New best est. 1RM").font(.outfit(13)).foregroundStyle(p.muted)
                                    }
                                    Spacer()
                                    Text("\(UnitFormat.weight(pb.bestKg, store.units, decimals: 0)) est. 1RM")
                                        .font(.sora(15, .heavy)).foregroundStyle(p.primary)
                                }
                            }
                        }
                    }
                    .riseIn(0.1)
                } else {
                    GlassCard(padding: 14) {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles").font(.system(size: 16, weight: .bold)).foregroundStyle(p.primary)
                            Text("Solid work. Keep showing up — the PBs follow consistency.")
                                .font(.outfit(14)).foregroundStyle(p.muted)
                        }
                    }
                }

                ForEach(result.log.exercises) { ex in
                    GlassCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(ex.name).font(.outfit(16, .bold)).foregroundStyle(p.text)
                            ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, s in
                                Text(setLine(i: i, set: s)).font(.outfit(14)).foregroundStyle(p.muted)
                            }
                        }
                    }
                }

                PrimaryButton(title: "Done", icon: "checkmark") { onClose() }
                Spacer(minLength: 24)
            }
            .padding(20)
        }
    }

    private func finishStat(_ value: String, _ label: String, _ icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(p.primary)
            Text(value).font(.sora(18, .heavy)).foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.outfit(12)).foregroundStyle(p.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func setLine(i: Int, set: LoggedSet) -> String {
        if let secs = set.seconds { return "Set \(i + 1) · \(secs)s hold" }
        if set.weightKg > 0 { return "Set \(i + 1) · \(UnitFormat.weight(set.weightKg, store.units, decimals: 0)) × \(set.reps)" }
        return "Set \(i + 1) · \(set.reps) reps (bodyweight)"
    }
}
