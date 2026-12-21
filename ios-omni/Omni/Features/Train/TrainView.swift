import SwiftUI

// MARK: - Train tab

enum TrainTab: String, PillTabItem {
    case lift, run

    var title: String {
        switch self {
        case .lift: "Lift"
        case .run: "Run"
        }
    }
}

private enum TrainHistoryItem: Identifiable {
    case workout(WorkoutLog)
    case run(RunRecord)
    var id: String {
        switch self {
        case .workout(let w): "w-\(w.id)"
        case .run(let r): "r-\(r.id)"
        }
    }
    var date: Date {
        switch self {
        case .workout(let w): w.date
        case .run(let r): r.date
        }
    }
}

struct TrainView: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @RememberedTab("train") private var tab: TrainTab = .lift
    @State private var showSetup = false
    @State private var showManual = false
    @State private var showAllRuns = false
    @State private var showRunFlow = false
    @Environment(RunTracker.self) private var tracker
    @State private var editingWeekday: Int? = nil
    @State private var sessionRequest: TrainSessionRequest? = nil
    @State private var showEditDays = false
    @State private var showCoach = false
    @State private var showRankInfo = false
    @State private var historyLimit = 10
    @State private var openWorkout: WorkoutLog? = nil

    var body: some View {
        MainScreen(
            header: { LargeTitle(title: "Train") },
            tabs: { PillTabs(selection: $tab) },
            content: {
                Group {
                    switch tab {
                    case .lift: liftTab
                    case .run: runTab
                    }
                }
                .transition(.opacity)
            }
        )
        .animation(.easeInOut(duration: 0.2), value: tab)
        .sheet(isPresented: $showSetup) {
            TrainPlanSetupView()
                .environment(store).environment(data).environment(\.palette, store.palette)
        }
        .sheet(isPresented: $showManual) {
            TrainManualBuildView()
                .environment(store).environment(data).environment(\.palette, store.palette)
        }
        .sheet(isPresented: $showCoach) {
            TrainCoachChangeView()
                .environment(store).environment(data).environment(\.palette, store.palette)
        }
        .sheet(isPresented: $showRankInfo) {
            OmniSheet(title: "How ranks work") { rankInfo }
                .environment(store).environment(\.palette, store.palette)
        }
        .sheet(item: $openWorkout) { w in
            NavigationStack {
                TrainWorkoutDetailView(workout: w)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { openWorkout = nil } } }
            }
            .environment(store).environment(\.palette, store.palette)
        }
        .confirmationDialog("Which day do you want to edit?", isPresented: $showEditDays, titleVisibility: .visible) {
            ForEach(1...7, id: \.self) { wd in
                Button(TrainWeekday.fullName(wd)) { editingWeekday = wd }
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: Binding(get: { editingWeekday != nil }, set: { if !$0 { editingWeekday = nil } })) {
            if let wd = editingWeekday {
                TrainDayEditorView(weekday: wd)
                    .environment(store).environment(data).environment(\.palette, store.palette)
            }
        }
        .sheet(isPresented: $showAllRuns) {
            OmniSheet(title: "Recent runs") {
                ListCard {
                    ForEach(sortedRuns) { run in
                        RunRow(run: run)
                    }
                }
            }
            .environment(store).environment(data).environment(\.palette, store.palette)
        }
        .fullScreenCover(isPresented: $showRunFlow) {
            RunFlowView()
                .environment(store).environment(data).environment(tracker).environment(\.palette, store.palette)
                .preferredColorScheme(store.profile.isNight ? .dark : .light)
        }
        .fullScreenCover(item: $sessionRequest) { req in
            TrainSessionView(request: req)
                .environment(store).environment(data).environment(\.palette, store.palette)
        }
    }

    // MARK: - Lift

    private var liftTab: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            todayCard
            weekSection
            ranksSection
            planSection
            historySection
            friendsSection
        }
        .riseIn(0.05)
    }

    private var workedOutToday: Bool { store.data.workouts.contains { $0.day == DayKey.today } }

    private func minutes(_ day: PlanDay) -> Int {
        let seconds = day.exercises.reduce(0) { $0 + $1.sets * (45 + $1.restSeconds) }
        let m = Int((Double(seconds) / 60 / 5).rounded()) * 5
        return max(5, m)
    }

    private func exerciseCount(_ day: PlanDay) -> String {
        "\(day.exercises.count) \(day.exercises.count == 1 ? "exercise" : "exercises") · about \(minutes(day)) min"
    }

    @ViewBuilder
    private var todayCard: some View {
        if store.data.plan == nil {
            FlatCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text("No plan yet").font(.sora(22, .bold)).foregroundStyle(p.text)
                    Text("Get a weekly plan made for you, or just start lifting.")
                        .font(.outfit(15)).foregroundStyle(p.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    PrimaryButton(title: "Build my plan with AI", icon: "sparkles") { openAISetup() }
                    SecondaryButton(title: "Start workout", icon: "play.fill") { startEmptyWorkout() }
                    SecondaryButton(title: "Start run", icon: "figure.run") { showRunFlow = true }
                    Button { showManual = true } label: {
                        Text("Build a plan by hand").font(.outfit(14, .semibold)).foregroundStyle(p.accentText)
                    }
                    .buttonStyle(.bounce)
                    .frame(maxWidth: .infinity)
                }
            }
        } else {
            let day = store.todayPlanDay
            let rest = day == nil || day?.isRest == true
            FlatCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Today · \(TrainWeekday.fullName(TrainWeekday.today))")
                            .font(.outfit(13, .semibold)).foregroundStyle(p.accentText)
                        Spacer()
                        if workedOutToday {
                            Label("Done", systemImage: "checkmark")
                                .font(.outfit(12, .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(p.success, in: .capsule)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(rest ? "Rest day" : (day?.title ?? "Rest day")).font(.sora(24, .bold)).foregroundStyle(p.text)
                        Text(rest ? "Rest and recover, or start a workout of your own." : exerciseCount(day!))
                            .font(.outfit(14)).foregroundStyle(p.muted)
                    }
                    if let day, !rest {
                        PrimaryButton(title: workedOutToday ? "Start again" : "Start \(day.title)", icon: "play.fill") { startDay(day) }
                    } else {
                        PrimaryButton(title: "Start workout", icon: "play.fill") { startEmptyWorkout() }
                    }
                    SecondaryButton(title: "Start run", icon: "figure.run") { showRunFlow = true }
                    Button { startEmptyWorkout() } label: {
                        Text("Start an empty workout").font(.outfit(14, .semibold)).foregroundStyle(p.accentText)
                    }
                    .buttonStyle(.bounce)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func openAISetup() {
        let used = max(store.data.usage.aiPlansLifetime ?? 0, store.data.plan?.isAI == true ? 1 : 0)
        if !store.profile.isPremium && used >= 1 {
            store.showPaywall = true
        } else {
            showSetup = true
        }
    }

    // MARK: This week

    private enum DotKind { case done, run, both, planned, rest, none }

    private func dotKind(_ wd: Int) -> DotKind {
        let cal = Calendar.current
        let date = cal.date(byAdding: .day, value: wd - TrainWeekday.today, to: cal.startOfDay(for: .now)) ?? .now
        let key = DayKey.key(date)
        let lifted = store.data.workouts.contains { $0.day == key }
        let ran = data.allRuns.contains { cal.isDate($0.date, inSameDayAs: date) }
        if lifted && ran { return .both }
        if lifted { return .done }
        if ran { return .run }
        if let d = store.planDay(for: wd) { return d.isRest ? .rest : .planned }
        return .none
    }

    private var weekSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "This week")
            FlatCard {
                VStack(spacing: 14) {
                    HStack(spacing: 0) {
                        ForEach(1...7, id: \.self) { wd in weekDot(wd) }
                    }
                    HStack(spacing: 14) {
                        legend("dumbbell", "Planned"); legend("checkmark", "Done"); legend("figure.run", "Run"); legend("moon.fill", "Rest")
                    }
                }
            }
        }
    }

    private func legend(_ icon: String, _ t: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold))
            Text(t).font(.outfit(11, .medium))
        }
        .foregroundStyle(p.muted)
    }

    private func weekDot(_ wd: Int) -> some View {
        let kind = dotKind(wd)
        let isToday = TrainWeekday.isToday(wd)
        let filled = kind == .done || kind == .run || kind == .both
        let icon: String
        switch kind {
        case .done: icon = "checkmark"
        case .run: icon = "figure.run"
        case .both: icon = "dumbbell.fill"
        case .planned: icon = "dumbbell"
        case .rest: icon = "moon.fill"
        case .none: icon = ""
        }
        let label: String = {
            switch kind {
            case .done: "done"
            case .run: "run done"
            case .both: "workout and run done"
            case .planned: "workout planned"
            case .rest: "rest day"
            case .none: "nothing planned"
            }
        }()
        return Button {
            if store.planDay(for: wd) != nil { Haptics.tap(); editingWeekday = wd }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle().fill(filled ? p.primary : p.card)
                    if kind == .none {
                        Circle().strokeBorder(p.muted.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    }
                    if kind == .both {
                        HStack(spacing: 1) {
                            Image(systemName: "dumbbell.fill").font(.system(size: 9, weight: .bold))
                            Image(systemName: "figure.run").font(.system(size: 9, weight: .bold))
                        }.foregroundStyle(.white)
                    } else if !icon.isEmpty {
                        Image(systemName: icon).font(.system(size: 13, weight: .bold))
                            .foregroundStyle(filled ? .white : p.muted)
                    }
                    if isToday { Circle().strokeBorder(p.accentText, lineWidth: 2).padding(-4) }
                }
                .frame(width: 34, height: 34)
                Text(TrainWeekday.shortName(wd)).font(.outfit(11, .semibold))
                    .foregroundStyle(isToday ? p.accentText : p.muted)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bounce)
        .accessibilityLabel("\(TrainWeekday.fullName(wd)), \(label)\(isToday ? ", today" : "")")
    }

    // MARK: Strength ranks

    private var ranksSection: some View {
        let lifts = StrengthRanks.lifts(store: store)
        let overall = StrengthRanks.overall(store: store)
        return VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "Strength ranks")
            FlatCard {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(overall.map { "Overall \($0.title)" } ?? "Not ranked yet")
                            .font(.sora(18, .bold)).foregroundStyle(p.text)
                        Spacer()
                        if let overall { RankPill(tier: overall) }
                    }
                    if lifts.isEmpty {
                        Text("Log a set of bench, squat, deadlift, overhead press, barbell row or pull-ups to earn your first rank.")
                            .font(.outfit(14)).foregroundStyle(p.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ForEach(lifts) { r in liftRankRow(r) }
                    }
                    Button { showRankInfo = true } label: {
                        Text("How ranks work").font(.outfit(14, .semibold)).foregroundStyle(p.accentText)
                    }
                    .buttonStyle(.bounce)
                }
            }
        }
    }

    private func liftRankRow(_ r: LiftRank) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(r.lift.title).font(.outfit(15, .semibold)).foregroundStyle(p.text)
                Spacer()
                RankPill(tier: r.tier, small: true)
            }
            Text(bestText(r)).font(.outfit(13)).foregroundStyle(p.muted)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(p.border.opacity(0.6))
                    Capsule().fill(r.tier.color).frame(width: g.size.width * (r.toNext == nil ? 1 : r.progress))
                }
            }
            .frame(height: 6)
            Text(gapText(r)).font(.outfit(12)).foregroundStyle(p.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private func bestText(_ r: LiftRank) -> String {
        r.lift.usesReps ? "\(Int(r.best)) reps in one set"
            : "\(TrainFormat.trim(roundHalf(UnitFormat.weightValue(r.best, store.units)))) \(UnitFormat.weightUnit(store.units)) est. 1RM"
    }

    private func gapText(_ r: LiftRank) -> String {
        guard let next = r.tier.next, let need = r.toNext else { return "Top rank reached" }
        if r.lift.usesReps { return "\(max(1, Int(ceil(need)))) more reps to \(next.title)" }
        let amt = TrainFormat.roundedUpInUserUnits(kg: need, units: store.units)
        return "\(TrainFormat.trim(amt)) \(UnitFormat.weightUnit(store.units)) to \(next.title)"
    }

    private func roundHalf(_ v: Double) -> Double { (v * 2).rounded() / 2 }

    private var rankInfo: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Each ranked lift compares your best estimated one-rep max with your bodyweight (pull-ups use your best reps in one set). The tiers run Iron, Bronze, Silver, Gold, Platinum, Diamond. Your overall rank is the average of your lifts.")
                .font(.outfit(15)).foregroundStyle(p.muted)
                .fixedSize(horizontal: false, vertical: true)
            Text("Ranked lifts: bench press, squat, deadlift, overhead press, barbell row and pull-ups.")
                .font(.outfit(14)).foregroundStyle(p.muted)
            ForEach(RankedLift.allCases) { lift in
                let th = lift.thresholds(store.profile.sex)
                HStack(alignment: .top) {
                    Text(lift.title).font(.outfit(14, .semibold)).foregroundStyle(p.text).frame(width: 110, alignment: .leading)
                    Text(zip(RankTier.allCases.dropFirst(), th).map { t, v in
                        "\(t.title) \(lift.usesReps ? "\(Int(v)) reps" : "\(TrainFormat.trim(v))×")"
                    }.joined(separator: " · "))
                        .font(.outfit(12)).foregroundStyle(p.muted)
                }
            }
        }
    }

    // MARK: My plan

    @ViewBuilder
    private var planSection: some View {
        if let plan = store.data.plan {
            let days = plan.days.sorted { $0.weekday < $1.weekday }
            let n = days.filter { !$0.isRest }.count
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "My plan")
                FlatCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("\(n) workout \(n == 1 ? "day" : "days") a week").font(.sora(18, .bold)).foregroundStyle(p.text)
                        ForEach(days) { d in
                            Button { editingWeekday = d.weekday } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(TrainWeekday.shortName(d.weekday)).font(.outfit(14, .bold)).foregroundStyle(p.accentText).frame(width: 36, alignment: .leading)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(d.isRest ? "Rest" : d.title).font(.outfit(15, .semibold)).foregroundStyle(p.text)
                                        if !d.isRest {
                                            Text(exerciseCount(d)).font(.outfit(12)).foregroundStyle(p.muted)
                                        }
                                    }
                                    Spacer()
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                        HStack(spacing: 10) {
                            SecondaryButton(title: "Edit plan", icon: "slider.horizontal.3") { showEditDays = true }
                            SecondaryButton(title: "Ask coach to change it", icon: "bubble.left.fill") {
                                if store.profile.isPremium { showCoach = true } else { store.showPaywall = true }
                            }
                        }
                        Button { openAISetup() } label: {
                            Text("Build a new plan with AI").font(.outfit(14, .semibold)).foregroundStyle(p.accentText)
                        }
                        .buttonStyle(.bounce)
                    }
                }
            }
        }
    }

    // MARK: History

    private var historyItems: [TrainHistoryItem] {
        (store.data.workouts.map(TrainHistoryItem.workout) + data.allRuns.map(TrainHistoryItem.run))
            .sorted { $0.date > $1.date }
    }

    private var historySection: some View {
        let items = historyItems
        return VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "History")
            if items.isEmpty {
                FlatCard { EmptyNote(icon: "clock.arrow.circlepath", text: "Your finished workouts and runs will show up here.") }
            } else {
                ListCard {
                    ForEach(items.prefix(historyLimit)) { item in
                        switch item {
                        case .workout(let w): workoutRow(w)
                        case .run(let r): RunRow(run: r)
                        }
                    }
                }
                if items.count > historyLimit {
                    SecondaryButton(title: "Show more", icon: "chevron.down") { historyLimit += 10 }
                }
            }
        }
    }

    private func workoutRow(_ w: WorkoutLog) -> some View {
        Button { openWorkout = w } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(w.title).font(.outfit(16, .semibold)).foregroundStyle(p.text).lineLimit(1)
                    Text("\(w.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) · \(max(1, w.durationSeconds / 60)) min")
                        .font(.outfit(13)).foregroundStyle(p.muted)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(OmniStore.doneSets(of: w)) sets").font(.outfit(13, .semibold)).foregroundStyle(p.text)
                    Text(UnitFormat.weight(OmniStore.volumeKg(of: w), store.units, decimals: 0)).font(.outfit(12)).foregroundStyle(p.muted)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

// MARK: - Run

    private var sortedRuns: [RunRecord] { data.allRuns }

    private var runTab: some View {
        let week = data.runsThisWeek
        let units = store.units
        let meters = week.reduce(0) { $0 + $1.meters }
        let seconds = week.reduce(0) { $0 + $1.durationSeconds }
        let pace = RunMath.pace(meters: meters, seconds: Double(seconds), units: units)
        return VStack(alignment: .leading, spacing: Space.section) {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "This week")
                FlatCard {
                    HStack(alignment: .top, spacing: 0) {
                        StatColumn(value: RunFormat.distance(meters, units), label: units == .imperial ? "miles" : "kilometres")
                        StatColumn(value: "\(week.count)", label: week.count == 1 ? "run" : "runs")
                        StatColumn(value: RunFormat.pace(pace), label: "avg pace /\(RunFormat.unit(units))")
                    }
                }
                if tracker.isActive {
                    FlatCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Run in progress").font(.sora(17, .bold)).foregroundStyle(p.text)
                            Text("\(RunFormat.duration(tracker.movingSeconds)) · \(RunFormat.distance(tracker.distance, units)) \(RunFormat.unit(units))")
                                .font(.outfit(14)).foregroundStyle(p.muted).monospacedDigit()
                            PrimaryButton(title: "Back to your run", icon: "figure.run") { showRunFlow = true }
                        }
                    }
                } else {
                    PrimaryButton(title: "Start run", icon: "figure.run") { showRunFlow = true }
                }
                SecondaryButton(title: "Add a run by hand or import GPX", icon: "square.and.pencil") { showRunFlow = true }
            }
            .riseIn(0.05)

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(
                    title: "Recent runs",
                    seeAll: sortedRuns.count > 5 ? { showAllRuns = true } : nil
                )
                if sortedRuns.isEmpty {
                    FlatCard {
                        EmptyNote(icon: "figure.run", text: "No runs yet. Your finished runs will show up here.")
                    }
                } else {
                    ListCard {
                        ForEach(Array(sortedRuns.prefix(5))) { run in
                            RunRow(run: run)
                        }
                    }
                }
            }
            .riseIn(0.1)
        }
    }

    // MARK: - Friends

    private var friendsSection: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            if let challenge = data.challenges.first {
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel(title: "Active challenge", sample: data.isSample)
                    FlatCard {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(challenge.title).font(.sora(20, .bold)).foregroundStyle(p.text)
                            Text(endsInLabel(challenge.endsOn))
                                .font(.outfit(14)).foregroundStyle(p.muted)
                        }
                    }
                    ListCard {
                        ForEach(Array(challenge.ranked.enumerated()), id: \.element.id) { index, entry in
                            challengeRow(entry, position: index + 1, metric: challenge.metric)
                        }
                    }
                }
                .riseIn(0.05)
            } else {
                FlatCard {
                    EmptyNote(icon: "person.2.fill", text: "No active challenges right now. Start one and climb the leaderboard together.")
                }
                .riseIn(0.05)
            }
            SecondaryButton(title: "Start a challenge", icon: "plus") {
                store.showToast("Challenges with friends arrive in the next update")
            }
            .riseIn(0.1)
        }
    }

    private func challengeRow(_ entry: ChallengeEntry, position: Int, metric: ChallengeMetric) -> some View {
        HStack(spacing: 12) {
            Text("\(position)")
                .font(.sora(15, .bold)).foregroundStyle(p.muted).monospacedDigit()
                .frame(width: 22, alignment: .leading)
            InitialsAvatar(initials: initials(for: entry.name), hue: entry.hue)
            Text(entry.name)
                .font(.outfit(16, .semibold))
                .foregroundStyle(entry.isMe ? p.accentText : p.text)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(metric.format(entry.value))
                .font(.sora(15, .bold))
                .foregroundStyle(entry.isMe ? p.accentText : p.text)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private func initials(for name: String) -> String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    private func endsInLabel(_ endsOn: Date) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: endsOn)).day ?? 0
        if days <= 0 { return "Ends today" }
        if days == 1 { return "Ends in 1 day" }
        return "Ends in \(days) days"
    }

    // MARK: - Actions

    private func startDay(_ day: PlanDay) {
        sessionRequest = TrainSessionRequest(title: day.title, focus: day.focus, planDay: day, exercises: day.exercises)
    }

    private func startEmptyWorkout() {
        sessionRequest = TrainSessionRequest(title: "Empty workout", focus: "Freestyle session", planDay: nil, exercises: [], isEmptyWorkout: true)
    }
}

// MARK: - Personal bests

struct TrainPersonalBestsView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(title: "Personal bests", subtitle: "Your strongest estimated 1RMs, chase them down.")
                if store.personalBests.isEmpty {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: "trophy.fill").font(.system(size: 24, weight: .bold)).foregroundStyle(RankColors.gold)
                            Text("No personal bests yet").font(.sora(18, .bold)).foregroundStyle(p.text)
                            Text("Finish a weighted set — even a light one — and your best est. 1RM lands here with the date you set it.")
                                .font(.outfit(15)).foregroundStyle(p.muted)
                        }
                    }
                } else {
                    ForEach(store.personalBests) { pb in
                        GlassCard(padding: 16) {
                            HStack(spacing: 14) {
                                Image(systemName: "medal.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(RankColors.gold)
                                    .frame(width: 42, height: 42).background(RankColors.gold.opacity(0.15), in: .circle)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pb.name).font(.outfit(16, .semibold)).foregroundStyle(p.text)
                                    Text("\(pb.date, formatter: Self.dateFmt) · best set \(pb.bestReps) reps").font(.outfit(13)).foregroundStyle(p.muted)
                                }
                                Spacer()
                                Text("\(UnitFormat.weight(pb.bestKg, store.units, decimals: 0)) est. 1RM")
                                    .font(.sora(15, .heavy)).foregroundStyle(p.primary)
                            }
                        }
                        .riseIn(0.03)
                    }
                }
                Spacer(minLength: 20)
            }
            .padding(20)
        }
        .scrollContentBackground(.hidden)
        .background { Color.clear }
        .navigationBarTitleDisplayMode(.inline)
    }

    static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .none; return f
    }()
}

// MARK: - History

struct TrainHistoryView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(title: "Workout history", subtitle: "Every session you've finished, in one place.")
                if store.data.workouts.isEmpty {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: "clock.arrow.circlepath").font(.system(size: 24, weight: .bold)).foregroundStyle(p.primary)
                            Text("No workouts yet").font(.sora(18, .bold)).foregroundStyle(p.text)
                            Text("Finish your first session and it will show up here — duration, volume and all the details.")
                                .font(.outfit(15)).foregroundStyle(p.muted)
                        }
                    }
                } else {
                    ForEach(store.data.workouts.sorted { $0.date > $1.date }) { w in
                        NavigationLink {
                            TrainWorkoutDetailView(workout: w).environment(store).environment(\.palette, store.palette)
                        } label: {
                            GlassCard(padding: 16) {
                                HStack(spacing: 14) {
                                    Image(systemName: "dumbbell.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                                        .frame(width: 42, height: 42).background(p.gradient, in: .circle)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(w.title).font(.outfit(16, .semibold)).foregroundStyle(p.text)
                                        Text("\(w.date, formatter: TrainPersonalBestsView.dateFmt) · \(OmniStore.durationLabel(w.durationSeconds)) · \(w.exercises.count) \(w.exercises.count == 1 ? "exercise" : "exercises")")
                                            .font(.outfit(13)).foregroundStyle(p.muted)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(UnitFormat.weight(OmniStore.volumeKg(of: w), store.units, decimals: 0))
                                            .font(.sora(15, .heavy)).foregroundStyle(p.text)
                                        Text("volume").font(.outfit(11)).foregroundStyle(p.muted)
                                    }
                                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(p.muted)
                                }
                            }
                        }
                        .buttonStyle(.bounce)
                        .riseIn(0.03)
                    }
                }
                Spacer(minLength: 20)
            }
            .padding(20)
        }
        .scrollContentBackground(.hidden)
        .background { Color.clear }
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TrainWorkoutDetailView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    let workout: WorkoutLog

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(workout.title).font(.sora(26, .heavy)).foregroundStyle(p.text)
                    Text("\(workout.date, formatter: TrainPersonalBestsView.dateFmt) · \(OmniStore.durationLabel(workout.durationSeconds)) · \(OmniStore.doneSets(of: workout)) sets")
                        .font(.outfit(14)).foregroundStyle(p.muted)
                }
                GlassCard(padding: 16) {
                    HStack(spacing: 16) {
                        detailStat(OmniStore.durationLabel(workout.durationSeconds), "duration")
                        detailStat(UnitFormat.weight(OmniStore.volumeKg(of: workout), store.units, decimals: 0), "volume")
                        detailStat("\(workout.exercises.count)", workout.exercises.count == 1 ? "exercise" : "exercises")
                    }
                }
                ForEach(workout.exercises) { ex in
                    GlassCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(ex.name).font(.outfit(17, .bold)).foregroundStyle(p.text)
                                Spacer()
                                Text("Target \(ex.targetSets) × \(ex.targetReps)").font(.outfit(12)).foregroundStyle(p.muted)
                            }
                            ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, s in
                                HStack {
                                    Text("Set \(i + 1)").font(.outfit(14)).foregroundStyle(p.muted).frame(width: 52, alignment: .leading)
                                    Text(setLine(s)).font(.outfit(15, .medium)).foregroundStyle(p.text)
                                    Spacer()
                                    if s.done { Image(systemName: "checkmark.circle.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(p.success) }
                                }
                            }
                        }
                    }
                    .riseIn(0.03)
                }
                Spacer(minLength: 20)
            }
            .padding(20)
        }
        .scrollContentBackground(.hidden)
        .background { Color.clear }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detailStat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 3) {
            Text(v).font(.sora(17, .heavy)).foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.7)
            Text(l).font(.outfit(12)).foregroundStyle(p.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func setLine(_ s: LoggedSet) -> String {
        if let secs = s.seconds { return "\(secs)s hold" }
        if s.weightKg > 0 { return "\(UnitFormat.weight(s.weightKg, store.units, decimals: 0)) × \(s.reps)" }
        return "\(s.reps) reps"
    }
}
