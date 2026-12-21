import Foundation

/// Omni's account data in the project's Supabase database (PostgREST), signed in with the
/// user's Rork Auth token. Row-level security keeps every user to their own rows.
nonisolated struct SupabaseDataSource: OmniDataSource {
    let isSample = false
    /// A valid Rork access token, or nil when signed out.
    let tokenProvider: @Sendable () async -> String?

    private var baseURL: String { Config.EXPO_PUBLIC_SUPABASE_URL }
    private var anonKey: String { Config.EXPO_PUBLIC_SUPABASE_ANON_KEY }

    enum SourceError: Error { case notSignedIn, http(Int) }

    // MARK: Coding

    private static let isoFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static let isoPlain = ISO8601DateFormatter()

    private static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let date = isoFraction.date(from: s) ?? isoPlain.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "Bad date \(s)"))
        }
        return d
    }
    private static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, enc in
            var c = enc.singleValueContainer(); try c.encode(isoFraction.string(from: date))
        }
        return e
    }

    // MARK: HTTP

    @discardableResult
    private func send(_ method: String, _ path: String, query: [URLQueryItem] = [], body: Data? = nil, prefer: String? = nil) async throws -> Data {
        guard let token = await tokenProvider() else { throw SourceError.notSignedIn }
        var comps = URLComponents(string: "\(baseURL)/rest/v1/\(path)")
        if !query.isEmpty { comps?.queryItems = query }
        guard let url = comps?.url else { throw SourceError.http(-1) }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue(anonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body { req.httpBody = body; req.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        let (data, response) = try await URLSession.shared.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard (200..<300).contains(code) else { throw SourceError.http(code) }
        return data
    }

    private func get<T: Decodable>(_ path: String, order: String? = nil, as: T.Type = T.self) async throws -> T {
        var q = [URLQueryItem(name: "select", value: "*")]
        if let order { q.append(URLQueryItem(name: "order", value: order)) }
        return try Self.decoder.decode(T.self, from: try await send("GET", path, query: q))
    }

    private func upsert<T: Encodable>(_ path: String, _ row: T, conflict: String) async throws {
        try await send("POST", path, query: [URLQueryItem(name: "on_conflict", value: conflict)],
                       body: try Self.encoder.encode(row), prefer: "resolution=merge-duplicates,return=minimal")
    }

    private func remove(_ path: String, _ filters: [URLQueryItem]) async throws {
        try await send("DELETE", path, query: filters)
    }

    // MARK: Rows

    private struct HabitRow: Codable {
        var id: UUID; var name: String; var emoji: String; var cadence: String
        var weeklyTimes: Int?; var amount: String?; var isRecovery: Bool
        enum CodingKeys: String, CodingKey {
            case id, name, emoji, cadence, amount
            case weeklyTimes = "weekly_times", isRecovery = "is_recovery"
        }
        init(_ h: Habit) {
            id = h.id; name = h.name; emoji = h.emoji; amount = h.amount; isRecovery = h.isRecovery
            switch h.cadence {
            case .daily: cadence = "daily"; weeklyTimes = nil
            case .weekly(let t): cadence = "weekly"; weeklyTimes = t
            }
        }
        var model: Habit {
            Habit(id: id, name: name, emoji: emoji,
                  cadence: cadence == "weekly" ? .weekly(times: weeklyTimes ?? 1) : .daily,
                  amount: amount, isRecovery: isRecovery)
        }
    }
    private struct LogRow: Codable {
        var id: UUID; var habitId: UUID; var day: String
        enum CodingKeys: String, CodingKey { case id, day; case habitId = "habit_id" }
    }
    private struct RunRow: Codable {
        var id: UUID; var ranAt: Date; var miles: Double; var durationSeconds: Int
        var distanceM: Double?; var series: [RunSample]?; var route: [RunCoord]?; var source: String?
        enum CodingKeys: String, CodingKey {
            case id, miles, series, route, source
            case ranAt = "ran_at", durationSeconds = "duration_seconds", distanceM = "distance_m"
        }
    }
    private struct FriendRow: Codable {
        var id: UUID; var name: String; var username: String; var hue: Double
    }
    private struct FeedRow: Codable {
        var id: UUID; var friend: Friend; var kind: FeedKind; var title: String
        var occurredAt: Date; var plusOnes: Int; var plusOnedByMe: Bool
        enum CodingKeys: String, CodingKey {
            case id, friend, kind, title
            case occurredAt = "occurred_at", plusOnes = "plus_ones", plusOnedByMe = "plus_oned_by_me"
        }
    }
    private struct ChallengeRow: Codable {
        var id: UUID; var title: String; var metric: ChallengeMetric; var endsOn: Date; var entries: [ChallengeEntry]
        enum CodingKeys: String, CodingKey { case id, title, metric, entries; case endsOn = "ends_on" }
    }
    private struct CheckInRow: Codable {
        var id: UUID; var takenAt: Date; var photoPaths: [String]; var read: PhysiqueRead?
        enum CodingKeys: String, CodingKey { case id, read; case takenAt = "taken_at"; case photoPaths = "photo_paths" }
    }
    private struct DateGoalRow: Codable {
        var id: UUID; var name: String; var emoji: String; var goalDate: Date; var targetKg: Double
        enum CodingKeys: String, CodingKey { case id, name, emoji; case goalDate = "goal_date"; case targetKg = "target_kg" }
    }
    private struct LiftGoalRow: Codable {
        var id: UUID; var lift: String; var targetKg: Double; var goalDate: Date
        enum CodingKeys: String, CodingKey { case id, lift; case targetKg = "target_kg"; case goalDate = "goal_date" }
    }
    private struct PrivacyRow: Codable {
        var activity: String; var shareGoalWeight: Bool
        enum CodingKeys: String, CodingKey { case activity; case shareGoalWeight = "share_goal_weight" }
    }
    private struct ScoreRow: Codable {
        var day: String; var parts: [ScorePart]; var total: Int
    }

    // MARK: OmniDataSource

    func loadHabits() async throws -> [Habit] {
        try await get("habits", order: "created_at", as: [HabitRow].self).map(\.model)
    }
    func saveHabit(_ habit: Habit) async throws { try await upsert("habits", HabitRow(habit), conflict: "id") }
    func deleteHabit(id: UUID) async throws { try await remove("habits", [URLQueryItem(name: "id", value: "eq.\(id.uuidString)")]) }

    func loadHabitLogs() async throws -> [HabitLog] {
        try await get("habit_logs", as: [LogRow].self).map { HabitLog(id: $0.id, habitId: $0.habitId, day: $0.day) }
    }
    func setHabitDone(habitId: UUID, day: String, done: Bool) async throws {
        if done {
            try await upsert("habit_logs", LogRow(id: UUID(), habitId: habitId, day: day), conflict: "habit_id,day")
        } else {
            try await remove("habit_logs", [URLQueryItem(name: "habit_id", value: "eq.\(habitId.uuidString)"),
                                             URLQueryItem(name: "day", value: "eq.\(day)")])
        }
    }

    func loadRuns() async throws -> [RunRecord] {
        try await get("runs", order: "ran_at.desc", as: [RunRow].self)
            .map { RunRecord(id: $0.id, date: $0.ranAt, miles: $0.miles, durationSeconds: $0.durationSeconds,
                             distanceM: $0.distanceM, series: $0.series, route: $0.route, source: $0.source) }
    }

    func saveRun(_ run: RunRecord) async throws {
        try await upsert("runs", RunRow(id: run.id, ranAt: run.date, miles: run.miles, durationSeconds: run.durationSeconds,
                                        distanceM: run.distanceM, series: run.series, route: run.route, source: run.source),
                         conflict: "id")
    }

    func loadFriends() async throws -> [Friend] {
        try await get("friends", order: "name", as: [FriendRow].self).map { Friend(id: $0.id, name: $0.name, username: $0.username, hue: $0.hue) }
    }
    func loadFeed() async throws -> [FeedItem] {
        try await get("feed_items", order: "occurred_at.desc", as: [FeedRow].self).map {
            FeedItem(id: $0.id, friend: $0.friend, kind: $0.kind, title: $0.title, date: $0.occurredAt,
                     plusOnes: $0.plusOnes, plusOnedByMe: $0.plusOnedByMe)
        }
    }
    func setPlusOne(itemId: UUID, on: Bool) async throws {
        let rows = try await get("feed_items", as: [FeedRow].self).filter { $0.id == itemId }
        guard let row = rows.first, row.plusOnedByMe != on else { return }
        struct Patch: Encodable { var plus_oned_by_me: Bool; var plus_ones: Int }
        try await send("PATCH", "feed_items", query: [URLQueryItem(name: "id", value: "eq.\(itemId.uuidString)")],
                       body: try Self.encoder.encode(Patch(plus_oned_by_me: on, plus_ones: max(0, row.plusOnes + (on ? 1 : -1)))))
    }
    func loadChallenges() async throws -> [Challenge] {
        try await get("challenges", order: "ends_on", as: [ChallengeRow].self)
            .map { Challenge(id: $0.id, title: $0.title, metric: $0.metric, endsOn: $0.endsOn, entries: $0.entries) }
    }

    func loadCheckIns() async throws -> [PhysiqueCheckIn] {
        try await get("check_ins", order: "taken_at.desc", as: [CheckInRow].self)
            .map { PhysiqueCheckIn(id: $0.id, date: $0.takenAt, photoPaths: $0.photoPaths, read: $0.read) }
    }

    func loadDateGoals() async throws -> [DateGoal] {
        try await get("date_goals", order: "goal_date", as: [DateGoalRow].self)
            .map { DateGoal(id: $0.id, name: $0.name, emoji: $0.emoji, date: $0.goalDate, targetKg: $0.targetKg) }
    }
    func saveDateGoal(_ goal: DateGoal) async throws {
        try await upsert("date_goals", DateGoalRow(id: goal.id, name: goal.name, emoji: goal.emoji, goalDate: goal.date, targetKg: goal.targetKg), conflict: "id")
    }
    func deleteDateGoal(id: UUID) async throws { try await remove("date_goals", [URLQueryItem(name: "id", value: "eq.\(id.uuidString)")]) }
    func loadLiftGoals() async throws -> [LiftGoal] {
        try await get("lift_goals", order: "goal_date", as: [LiftGoalRow].self)
            .map { LiftGoal(id: $0.id, lift: $0.lift, targetKg: $0.targetKg, date: $0.goalDate) }
    }

    func loadPrivacy() async throws -> PrivacySettings {
        let rows: [PrivacyRow] = try await get("privacy_settings")
        guard let r = rows.first else { return PrivacySettings() }
        return PrivacySettings(activity: ActivityVisibility(rawValue: r.activity) ?? .friends, shareGoalWeight: r.shareGoalWeight)
    }
    func savePrivacy(_ settings: PrivacySettings) async throws {
        try await upsert("privacy_settings", PrivacyRow(activity: settings.activity.rawValue, shareGoalWeight: settings.shareGoalWeight), conflict: "user_id")
    }

    func saveScore(_ score: DailyScore) async throws {
        try await upsert("score_days", ScoreRow(day: score.day, parts: score.parts, total: score.total), conflict: "user_id,day")
    }
}
