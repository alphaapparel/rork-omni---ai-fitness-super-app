import Foundation
import SwiftUI

/// Where Omni's account-level data comes from. Today: `SampleDataSource` (on device).
/// Later: a Supabase source reading the web app's tables for the same users.
/// Swap it in `OmniApp` — no screen talks to a source directly.
nonisolated protocol OmniDataSource: Sendable {
    /// True while the data is sample data (screens show a "Sample" tag).
    var isSample: Bool { get }

    func loadHabits() async throws -> [Habit]
    func saveHabit(_ habit: Habit) async throws
    func deleteHabit(id: UUID) async throws
    func loadHabitLogs() async throws -> [HabitLog]
    func setHabitDone(habitId: UUID, day: String, done: Bool) async throws

    func loadRuns() async throws -> [RunRecord]

    func loadFriends() async throws -> [Friend]
    func loadFeed() async throws -> [FeedItem]
    func setPlusOne(itemId: UUID, on: Bool) async throws
    func loadChallenges() async throws -> [Challenge]

    func loadCheckIns() async throws -> [PhysiqueCheckIn]

    func loadDateGoals() async throws -> [DateGoal]
    func saveDateGoal(_ goal: DateGoal) async throws
    func deleteDateGoal(id: UUID) async throws
    func loadLiftGoals() async throws -> [LiftGoal]

    func loadPrivacy() async throws -> PrivacySettings
    func savePrivacy(_ settings: PrivacySettings) async throws

    /// One row per user per day (score_days).
    func saveScore(_ score: DailyScore) async throws

    /// Upserts one run by id (account sources only; the sample source ignores it).
    func saveRun(_ run: RunRecord) async throws
}

/// The single place screens read and change account-level data.
@Observable
final class OmniData {
    private var source: any OmniDataSource

    private(set) var isSample: Bool
    private(set) var loaded = false
    private(set) var loadError: String? = nil

    private(set) var habits: [Habit] = []
    private(set) var habitLogs: [HabitLog] = []
    /// Runs saved to the signed-in account.
    private(set) var runs: [RunRecord] = []
    /// Runs recorded on this phone (always kept, with routes). Uploaded to the account when signed in.
    private(set) var localRuns: [RunRecord] = RunLibrary.load()
    private(set) var friends: [Friend] = []
    private(set) var feed: [FeedItem] = []
    private(set) var challenges: [Challenge] = []
    private(set) var checkIns: [PhysiqueCheckIn] = []
    private(set) var dateGoals: [DateGoal] = []
    private(set) var liftGoals: [LiftGoal] = []
    private(set) var privacy = PrivacySettings()

    init(source: any OmniDataSource) {
        self.source = source
        self.isSample = source.isSample
    }

    /// Switch between the on-device sample source and the signed-in account's database.
    func use(source newSource: any OmniDataSource) async {
        source = newSource
        isSample = newSource.isSample
        loaded = false
        habits = []; habitLogs = []; runs = []; friends = []; feed = []; challenges = []
        checkIns = []; dateGoals = []; liftGoals = []; privacy = PrivacySettings()
        await load()
    }

    func load() async {
        do {
            async let h = source.loadHabits()
            async let l = source.loadHabitLogs()
            async let r = source.loadRuns()
            async let f = source.loadFriends()
            async let fe = source.loadFeed()
            async let c = source.loadChallenges()
            async let ci = source.loadCheckIns()
            async let dg = source.loadDateGoals()
            async let lg = source.loadLiftGoals()
            async let pv = source.loadPrivacy()
            (habits, habitLogs, runs, friends, feed, challenges, checkIns, dateGoals, liftGoals, privacy) =
                try await (h, l, r, f, fe, c, ci, dg, lg, pv)
            loadError = nil
            await uploadMissingRuns()
        } catch {
            loadError = "Couldn't load your data. Pull to try again."
        }
        loaded = true
    }

    // MARK: Habits

    func isDone(_ habit: Habit, on day: String = DayKey.today) -> Bool {
        habitLogs.contains { $0.habitId == habit.id && $0.day == day }
    }

    func doneCount(on day: String = DayKey.today) -> Int {
        habits.filter { isDone($0, on: day) }.count
    }

    func streak(for habit: Habit) -> Int {
        HabitStreaks.streak(for: habit, logs: habitLogs)
    }

    /// Times done this Mon–Sun week (for weekly habits).
    func timesThisWeek(_ habit: Habit) -> Int {
        let cal = HabitStreaks.isoCalendar
        guard let week = cal.dateInterval(of: .weekOfYear, for: .now) else { return 0 }
        return habitLogs.filter { $0.habitId == habit.id }.compactMap { DayKey.date($0.day) }.filter { week.contains($0) }.count
    }

    func toggle(_ habit: Habit, day: String = DayKey.today) {
        let done = !isDone(habit, on: day)
        if done {
            habitLogs.append(HabitLog(habitId: habit.id, day: day))
        } else {
            habitLogs.removeAll { $0.habitId == habit.id && $0.day == day }
        }
        Task { try? await source.setHabitDone(habitId: habit.id, day: day, done: done) }
    }

    func addHabit(_ habit: Habit) {
        guard !habits.contains(where: { $0.name.lowercased() == habit.name.lowercased() }) else { return }
        var h = habit
        h.id = UUID()
        habits.append(h)
        Task { try? await source.saveHabit(h) }
    }

    func removeHabit(_ habit: Habit) {
        habits.removeAll { $0.id == habit.id }
        habitLogs.removeAll { $0.habitId == habit.id }
        Task { try? await source.deleteHabit(id: habit.id) }
    }

    // MARK: Feed

    func togglePlusOne(_ item: FeedItem) {
        guard let i = feed.firstIndex(where: { $0.id == item.id }) else { return }
        feed[i].plusOnedByMe.toggle()
        feed[i].plusOnes += feed[i].plusOnedByMe ? 1 : -1
        let on = feed[i].plusOnedByMe
        Task { try? await source.setPlusOne(itemId: item.id, on: on) }
    }

    // MARK: Goals

    func addDateGoal(_ goal: DateGoal) {
        dateGoals.append(goal)
        dateGoals.sort { $0.date < $1.date }
        Task { try? await source.saveDateGoal(goal) }
    }

    func removeDateGoal(_ goal: DateGoal) {
        dateGoals.removeAll { $0.id == goal.id }
        Task { try? await source.deleteDateGoal(id: goal.id) }
    }

    // MARK: Privacy

    func setPrivacy(_ settings: PrivacySettings) {
        privacy = settings
        Task { try? await source.savePrivacy(settings) }
    }

    // MARK: Runs

    /// Every run: this phone's plus the account's, newest first.
    var allRuns: [RunRecord] {
        let known = Set(localRuns.map(\.id))
        return (localRuns + runs.filter { !known.contains($0.id) }).sorted { $0.date > $1.date }
    }

    var runsThisWeek: [RunRecord] {
        let cal = HabitStreaks.isoCalendar
        guard let week = cal.dateInterval(of: .weekOfYear, for: .now) else { return [] }
        return allRuns.filter { week.contains($0.date) }
    }

    /// Keeps the run on this phone, then uploads it when signed in. False when either step failed
    /// (the run is still on the phone and the next load retries the upload).
    @discardableResult
    func saveRun(_ run: RunRecord) async -> Bool {
        if let i = localRuns.firstIndex(where: { $0.id == run.id }) { localRuns[i] = run } else { localRuns.append(run) }
        guard RunLibrary.save(localRuns) else { return false }
        if !source.isSample {
            do { try await source.saveRun(run); if !runs.contains(where: { $0.id == run.id }) { runs.append(run) } }
            catch { return false }
        }
        return true
    }

    func wipeLocalRuns() { localRuns = []; RunLibrary.wipe() }

    private func uploadMissingRuns() async {
        guard !source.isSample else { return }
        let have = Set(runs.map(\.id))
        for run in localRuns where !have.contains(run.id) {
            if (try? await source.saveRun(run)) != nil { runs.append(run) }
        }
    }

    // MARK: Score

    func scoreInput(day: String, store: OmniStore) -> ScoreEngine.Input {
        let totals = store.totals(on: day)
        let targets = store.profile.targets
        let date = DayKey.date(day) ?? .now
        let cal = Calendar.current
        let weekday = ((cal.component(.weekday, from: date) + 5) % 7) + 1
        let planDay = store.data.plan?.days.first { $0.weekday == weekday }
        let trainingPlanned = planDay.map { !$0.isRest && !$0.exercises.isEmpty } ?? false
        let trained = store.data.workouts.contains { $0.day == day } || allRuns.contains { DayKey.key($0.date) == day }
        var restDay = false
        for back in 0..<7 {
            guard let d = cal.date(byAdding: .day, value: -back, to: date) else { continue }
            let k = DayKey.key(d)
            if !store.data.workouts.contains(where: { $0.day == k }) && !allRuns.contains(where: { DayKey.key($0.date) == k }) {
                restDay = true
                break
            }
        }
        let recovery = habits.filter(\.isRecovery)
        return ScoreEngine.Input(
            day: day,
            caloriesEaten: totals.calories,
            calorieTarget: targets.calories,
            proteinEaten: totals.protein,
            proteinTarget: targets.protein,
            anyFoodLogged: !store.foods(on: day).isEmpty,
            trainingPlanned: trainingPlanned,
            trained: trained,
            sleepHours: store.sleep(on: day)?.hours,
            sleepGoal: store.profile.sleepGoalHours,
            restDayThisWeek: restDay,
            recoveryHabitsDone: recovery.filter { isDone($0, on: day) }.count,
            recoveryHabitsTotal: recovery.count,
            habitsDone: doneCount(on: day),
            habitsTotal: habits.count
        )
    }

    func score(day: String = DayKey.today, store: OmniStore) -> DailyScore {
        ScoreEngine.score(scoreInput(day: day, store: store))
    }

    /// Last 7 days, oldest first.
    func scoreWeek(store: OmniStore) -> [DailyScore] {
        (0..<7).reversed().compactMap { back in
            Calendar.current.date(byAdding: .day, value: -back, to: .now).map { score(day: DayKey.key($0), store: store) }
        }
    }

    /// Persist today's score (score_days upsert). Call after something is logged.
    func recordScore(store: OmniStore) {
        let s = score(store: store)
        Task { try? await source.saveScore(s) }
    }

    // MARK: Weight history

    /// Real weigh-ins once there are a few; sample history before that so the screen shows its layout.
    func weightHistory(real: [WeightEntry]) -> (entries: [WeightEntry], isSample: Bool) {
        if real.count >= 2 || !isSample { return (real, false) }
        return (SampleDataSource.sampleWeights(endingAt: real.last?.kg), true)
    }
}
