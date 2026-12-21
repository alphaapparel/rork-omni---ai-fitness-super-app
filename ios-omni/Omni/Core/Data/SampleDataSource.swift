import Foundation

/// On-device sample data for the sections that will later come from Supabase.
/// Seeded relative to today on first launch and saved to `omni-sample.json`, so taps survive relaunch.
actor SampleDataSource: OmniDataSource {
    nonisolated let isSample = true

    private struct Snapshot: Codable {
        var habits: [Habit]
        var habitLogs: [HabitLog]
        var runs: [RunRecord]
        var friends: [Friend]
        var feed: [FeedItem]
        var challenges: [Challenge]
        var checkIns: [PhysiqueCheckIn]
        var dateGoals: [DateGoal]
        var liftGoals: [LiftGoal]
        var privacy: PrivacySettings
        var scores: [DailyScore]
    }

    private var snap: Snapshot
    private let url: URL

    init(fileName: String = "omni-sample.json") {
        let url = URL.documentsDirectory.appending(path: fileName)
        self.url = url
        if let raw = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode(Snapshot.self, from: raw) {
            snap = decoded
        } else {
            snap = Self.seed()
        }
    }

    private func persist() {
        if let raw = try? JSONEncoder().encode(snap) {
            try? raw.write(to: url, options: [.atomic, .completeFileProtection])
        }
    }

    // MARK: OmniDataSource

    func loadHabits() async throws -> [Habit] { snap.habits }
    func saveHabit(_ habit: Habit) async throws {
        if let i = snap.habits.firstIndex(where: { $0.id == habit.id }) { snap.habits[i] = habit } else { snap.habits.append(habit) }
        persist()
    }
    func deleteHabit(id: UUID) async throws {
        snap.habits.removeAll { $0.id == id }
        snap.habitLogs.removeAll { $0.habitId == id }
        persist()
    }
    func loadHabitLogs() async throws -> [HabitLog] { snap.habitLogs }
    func setHabitDone(habitId: UUID, day: String, done: Bool) async throws {
        snap.habitLogs.removeAll { $0.habitId == habitId && $0.day == day }
        if done { snap.habitLogs.append(HabitLog(habitId: habitId, day: day)) }
        persist()
    }

    /// Runs are real now (kept on the phone by `RunLibrary`), so the sample source has none.
    func loadRuns() async throws -> [RunRecord] { [] }
    func saveRun(_ run: RunRecord) async throws {}

    func loadFriends() async throws -> [Friend] { snap.friends }
    func loadFeed() async throws -> [FeedItem] { snap.feed.sorted { $0.date > $1.date } }
    func setPlusOne(itemId: UUID, on: Bool) async throws {
        guard let i = snap.feed.firstIndex(where: { $0.id == itemId }), snap.feed[i].plusOnedByMe != on else { return }
        snap.feed[i].plusOnedByMe = on
        snap.feed[i].plusOnes += on ? 1 : -1
        persist()
    }
    func loadChallenges() async throws -> [Challenge] { snap.challenges }

    func loadCheckIns() async throws -> [PhysiqueCheckIn] { snap.checkIns.sorted { $0.date < $1.date } }

    func loadDateGoals() async throws -> [DateGoal] { snap.dateGoals.sorted { $0.date < $1.date } }
    func saveDateGoal(_ goal: DateGoal) async throws {
        if let i = snap.dateGoals.firstIndex(where: { $0.id == goal.id }) { snap.dateGoals[i] = goal } else { snap.dateGoals.append(goal) }
        persist()
    }
    func deleteDateGoal(id: UUID) async throws {
        snap.dateGoals.removeAll { $0.id == id }
        persist()
    }
    func loadLiftGoals() async throws -> [LiftGoal] { snap.liftGoals }

    func loadPrivacy() async throws -> PrivacySettings { snap.privacy }
    func savePrivacy(_ settings: PrivacySettings) async throws {
        snap.privacy = settings
        persist()
    }

    func saveScore(_ score: DailyScore) async throws {
        snap.scores.removeAll { $0.day == score.day }
        snap.scores.append(score)
        snap.scores = Array(snap.scores.sorted { $0.day > $1.day }.prefix(90))
        persist()
    }

    // MARK: Seed

    private static func daysAgo(_ n: Int, hour: Int = 12) -> Date {
        let cal = Calendar.current
        let d = cal.date(byAdding: .day, value: -n, to: .now) ?? .now
        return cal.date(bySettingHour: hour, minute: 0, second: 0, of: d) ?? d
    }

    private static func daysAhead(_ n: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: n, to: Calendar.current.startOfDay(for: .now)) ?? .now
    }

    private static func seed() -> Snapshot {
        let lb = 0.45359237
        let water = Habit(name: "Water", emoji: "💧", amount: "8 glasses")
        let creatine = Habit(name: "Creatine", emoji: "💊", amount: "5 g")
        let stretch = Habit(name: "Stretch", emoji: "🧘", amount: "10 min", isRecovery: true)
        let sauna = Habit(name: "Sauna", emoji: "🧖", cadence: .weekly(times: 3), amount: "20 min", isRecovery: true)
        let reading = Habit(name: "Reading", emoji: "📖", amount: "20 min")

        // Past days only — today starts unchecked so the user can tap.
        var logs: [HabitLog] = []
        func log(_ h: Habit, _ days: [Int]) {
            for d in days { logs.append(HabitLog(habitId: h.id, day: DayKey.key(daysAgo(d)))) }
        }
        log(water, Array(1...12))
        log(creatine, Array(1...21).filter { $0 != 9 })
        log(stretch, [1, 2, 4, 5, 6, 8])
        log(sauna, [2, 4, 6, 9, 11, 13, 16, 18])
        log(reading, [1, 3, 4, 7])

        let runs = [
            RunRecord(date: daysAgo(1, hour: 7), miles: 3.1, durationSeconds: 27 * 60 + 40),
            RunRecord(date: daysAgo(3, hour: 7), miles: 4.2, durationSeconds: 38 * 60 + 5),
            RunRecord(date: daysAgo(6, hour: 8), miles: 6.0, durationSeconds: 56 * 60 + 12),
            RunRecord(date: daysAgo(8, hour: 7), miles: 3.0, durationSeconds: 27 * 60 + 2),
            RunRecord(date: daysAgo(10, hour: 18), miles: 3.5, durationSeconds: 32 * 60 + 20),
            RunRecord(date: daysAgo(13, hour: 8), miles: 5.2, durationSeconds: 49 * 60 + 30),
        ]

        let maya = Friend(name: "Maya Chen", username: "mayalifts", hue: 0.83)
        let jordan = Friend(name: "Jordan Reyes", username: "jreyes", hue: 0.58)
        let sam = Friend(name: "Sam Patel", username: "sampaces", hue: 0.08)
        let alex = Friend(name: "Alex Kim", username: "alexk", hue: 0.36)

        let feed = [
            FeedItem(friend: maya, kind: .pr, title: "New bench PR — 185 lb × 3", date: .now.addingTimeInterval(-40 * 60), plusOnes: 6),
            FeedItem(friend: sam, kind: .run, title: "Ran 6.2 mi at 8:41 /mi", date: .now.addingTimeInterval(-3 * 3600), plusOnes: 4),
            FeedItem(friend: jordan, kind: .rankUp, title: "Squat ranked up to Gold", date: daysAgo(1, hour: 19), plusOnes: 9),
            FeedItem(friend: alex, kind: .workout, title: "Finished Pull day · 52 min", date: daysAgo(1, hour: 8), plusOnes: 2),
            FeedItem(friend: maya, kind: .goal, title: "Hit a 30-day logging streak", date: daysAgo(2, hour: 21), plusOnes: 12),
            FeedItem(friend: sam, kind: .workout, title: "Finished Legs · 61 min", date: daysAgo(3, hour: 18), plusOnes: 3),
        ]

        let challenge = Challenge(
            title: "Bench ratio",
            metric: .liftRatio,
            endsOn: daysAhead(10),
            entries: [
                ChallengeEntry(name: maya.name, hue: maya.hue, value: 1.32),
                ChallengeEntry(name: "You", hue: 0.78, value: 1.18, isMe: true),
                ChallengeEntry(name: jordan.name, hue: jordan.hue, value: 1.11),
                ChallengeEntry(name: alex.name, hue: alex.hue, value: 0.97),
            ]
        )

        let checkIns = [
            PhysiqueCheckIn(date: daysAgo(35), read: PhysiqueRead(
                changes: "Starting point — baseline photos.",
                developed: ["Quads", "Forearms"],
                lagging: ["Upper chest", "Rear delts"],
                posture: "Shoulders roll slightly forward.",
                suggestions: ["Add incline pressing twice a week", "Face pulls at the end of pull days"])),
            PhysiqueCheckIn(date: daysAgo(4), read: PhysiqueRead(
                changes: "Waist looks tighter and shoulders look wider than five weeks ago.",
                developed: ["Shoulders", "Lats", "Quads"],
                lagging: ["Upper chest", "Calves"],
                posture: "Shoulders sit further back than last time.",
                suggestions: ["Keep incline pressing", "Add 3 sets of calf raises on leg days", "Hold protein near target"])),
        ]

        return Snapshot(
            habits: [water, creatine, stretch, sauna, reading],
            habitLogs: logs,
            runs: runs,
            friends: [maya, jordan, sam, alex],
            feed: feed,
            challenges: [challenge],
            checkIns: checkIns,
            dateGoals: [DateGoal(name: "Cancún trip", emoji: "🏝️", date: daysAhead(68), targetKg: 177 * lb)],
            liftGoals: [LiftGoal(lift: "Bench press", targetKg: 245 * lb, date: daysAhead(120))],
            privacy: PrivacySettings(),
            scores: []
        )
    }

    /// About five weeks of gently declining weigh-ins, ending near `endingAt` kg (or 86 kg).
    nonisolated static func sampleWeights(endingAt end: Double?) -> [WeightEntry] {
        let last = end ?? 86
        let wobble: [Double] = [0.3, -0.2, 0.1, 0.4, -0.1, 0.2, -0.3, 0.1, 0.0, 0.2, -0.2, 0.1]
        let points = 12
        return (0..<points).map { k in
            let daysBack = (points - 1 - k) * 3
            let date = daysAgo(daysBack, hour: 7)
            let kg = last + Double(daysBack) * 0.075 + (k == points - 1 ? 0 : wobble[k])
            return WeightEntry(date: date, day: DayKey.key(date), kg: (kg * 10).rounded() / 10)
        }
    }
}
