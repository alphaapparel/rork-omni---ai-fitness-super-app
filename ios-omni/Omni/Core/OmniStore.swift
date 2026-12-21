import Foundation
import SwiftUI

/// Everything Omni saves for the user, persisted as one JSON file on device.
nonisolated struct AppData: Codable, Sendable {
    var profile = UserProfile()
    var foods: [FoodEntry] = []
    var savedFoods: [SavedFood] = []
    var savedMeals: [SavedMeal] = []
    var water: [WaterEntry] = []
    var weights: [WeightEntry] = []
    var sleep: [SleepEntry] = []
    var plan: WorkoutPlan? = nil
    var workouts: [WorkoutLog] = []
    var badges: [BadgeRecord] = []
    var usage = UsageCounters()
    /// barcode → corrected item
    var barcodeCorrections: [String: FoodItem] = [:]
    /// day key → cached AI coach tip
    var coachTips: [String: String] = [:]
    /// day key → cached evening write-up
    var dayWriteups: [String: String] = [:]
}

enum Tab: Hashable { case train, progress, home, log, profile }

enum LogMethod: String, Identifiable, Hashable {
    case photo, barcode, text, saved
    var id: String { rawValue }
    var title: String {
        switch self {
        case .photo: "Photo"
        case .barcode: "Barcode"
        case .text: "Type it"
        case .saved: "Saved"
        }
    }
    var icon: String {
        switch self {
        case .photo: "camera.fill"
        case .barcode: "barcode.viewfinder"
        case .text: "text.cursor"
        case .saved: "bookmark.fill"
        }
    }
}

/// Request to open the food logging flow.
struct LogRequest: Identifiable, Equatable {
    let id = UUID()
    var method: LogMethod?
    var day: String
    var meal: MealType
    /// Foods to review straight away (search results, Usual, hand entry).
    var items: [FoodItem] = []
    var source: FoodSource = .text
}

@Observable
final class OmniStore {
    var data: AppData {
        didSet { scheduleSave() }
    }

    // UI state (not persisted)
    var tab: Tab = .home
    var logRequest: LogRequest? = nil
    var toast: String? = nil
    var showPaywall = false
    var limitNotice: LimitNotice? = nil

    private var saveTask: Task<Void, Never>?

    private static var fileURL: URL {
        URL.documentsDirectory.appending(path: "omni-data.json")
    }

    init() {
        if let raw = try? Data(contentsOf: Self.fileURL),
           let decoded = try? JSONDecoder().decode(AppData.self, from: raw) {
            data = decoded
        } else {
            data = AppData()
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let snapshot = data
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            if let raw = try? JSONEncoder().encode(snapshot) {
                try? raw.write(to: Self.fileURL, options: [.atomic, .completeFileProtection])
            }
        }
    }

    func saveNow() {
        if let raw = try? JSONEncoder().encode(data) {
            try? raw.write(to: Self.fileURL, options: [.atomic, .completeFileProtection])
        }
    }

    // MARK: - Convenience

    var profile: UserProfile {
        get { data.profile }
        set { data.profile = newValue }
    }

    var palette: Palette { profile.isNight ? .night : .day }
    var units: Units { profile.units }

    func openReview(_ items: [FoodItem], source: FoodSource, day: String, meal: MealType) {
        logRequest = LogRequest(method: nil, day: day, meal: meal, items: items, source: source)
    }

    func openLog(_ method: LogMethod?, day: String = DayKey.today, meal: MealType? = nil) {
        if method == .photo && !allow(.photo) { return }
        logRequest = LogRequest(method: method, day: day, meal: meal ?? MealType.guess())
    }

    func showToast(_ text: String) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(3.2))
            withAnimation(.easeOut(duration: 0.3)) { if toast == text { toast = nil } }
        }
    }

    // MARK: - Food

    func foods(on day: String) -> [FoodEntry] {
        data.foods.filter { $0.day == day }.sorted { $0.date < $1.date }
    }

    struct Totals { var calories = 0.0, protein = 0.0, carbs = 0.0, fat = 0.0 }

    func totals(on day: String) -> Totals {
        foods(on: day).reduce(into: Totals()) { t, e in
            t.calories += e.item.calories
            t.protein += e.item.protein
            t.carbs += e.item.carbs
            t.fat += e.item.fat
        }
    }

    func logFoods(_ items: [FoodItem], meal: MealType, day: String, source: FoodSource) {
        let now = Date()
        let date: Date
        if day == DayKey.today {
            date = now
        } else {
            // Keep the chosen day, at the current clock time.
            let base = DayKey.date(day) ?? now
            let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: now)
            date = Calendar.current.date(bySettingHour: comps.hour ?? 12, minute: comps.minute ?? 0, second: comps.second ?? 0, of: base) ?? base
        }
        for item in items {
            data.foods.append(FoodEntry(date: date, day: day, meal: meal, item: item, source: source))
        }
        Haptics.success()
        evaluateBadges()
    }

    func updateFood(_ entry: FoodEntry) {
        if let i = data.foods.firstIndex(where: { $0.id == entry.id }) { data.foods[i] = entry }
    }

    func deleteFood(_ id: UUID) {
        data.foods.removeAll { $0.id == id }
    }

    /// Foods the user commonly eats at this meal, most frequent first.
    func usualFoods(for meal: MealType, limit: Int = 6) -> [FoodItem] {
        var counts: [String: (Int, FoodItem)] = [:]
        for e in data.foods where e.meal == meal {
            let k = e.item.name.lowercased()
            counts[k] = ((counts[k]?.0 ?? 0) + 1, e.item)
        }
        return counts.values
            .filter { $0.0 >= 2 }
            .sorted { $0.0 > $1.0 }
            .prefix(limit)
            .map { var i = $0.1; i.id = UUID(); return i }
    }

    var recentFoods: [FoodEntry] {
        Array(data.foods.sorted { $0.date > $1.date }.prefix(3))
    }

    // MARK: - Water

    func water(on day: String) -> Double {
        data.water.filter { $0.day == day }.reduce(0) { $0 + $1.ml }
    }

    func addWater(_ ml: Double, day: String = DayKey.today) {
        data.water.append(WaterEntry(date: .now, day: day, ml: ml))
        if NutritionHealth.isOn { Task { await NutritionHealth.saveWater(ml: ml, date: .now) } }
        Haptics.success()
        evaluateBadges()
    }

    func undoWater(day: String = DayKey.today) {
        if let last = data.water.lastIndex(where: { $0.day == day }) {
            data.water.remove(at: last)
            Haptics.tap()
        }
    }

    // MARK: - Weight & sleep

    func logWeight(kg: Double, date: Date = .now) {
        let day = DayKey.key(date)
        data.weights.removeAll { $0.day == day }
        data.weights.append(WeightEntry(date: date, day: day, kg: kg))
        data.weights.sort { $0.date < $1.date }
        data.profile.weightKg = kg
        Haptics.success()
        evaluateBadges()
    }

    func logSleep(bedtime: Date, wake: Date, quality: Int?) {
        let day = DayKey.key(wake)
        data.sleep.removeAll { $0.day == day }
        data.sleep.append(SleepEntry(day: day, bedtime: bedtime, wake: wake, quality: quality))
        if NutritionHealth.isOn { Task { await NutritionHealth.saveSleep(start: bedtime, end: wake) } }
        Haptics.success()
    }

    func sleep(on day: String) -> SleepEntry? { data.sleep.first { $0.day == day } }

    // MARK: - Streak

    /// Days with food OR a workout logged, ending today (or yesterday if today is still empty).
    var streak: Int {
        let active = Set(data.foods.map(\.day)).union(data.workouts.map(\.day))
        var day = Date()
        if !active.contains(DayKey.key(day)) {
            day = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var count = 0
        while active.contains(DayKey.key(day)) {
            count += 1
            day = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }

    // MARK: - Usage (free limits)

    func usage(_ key: String, day: String = DayKey.today) -> Int {
        data.usage.daily[day]?[key] ?? 0
    }

    func bumpUsage(_ key: String, day: String = DayKey.today) {
        data.usage.daily[day, default: [:]][key, default: 0] += 1
    }

    // MARK: - Badges

    /// Renames the old strength badge ids on saved data.
    func migrateBadgeIDs() {
        for i in data.badges.indices {
            if data.badges[i].id == "gold-strength" { data.badges[i].id = "rank_gold" }
            if data.badges[i].id == "diamond-strength" { data.badges[i].id = "rank_diamond" }
        }
    }

    func hasBadge(_ id: String) -> Bool { data.badges.contains { $0.id == id } }

    func award(_ id: String) {
        guard !hasBadge(id), let badge = Badge.all.first(where: { $0.id == id }) else { return }
        data.badges.append(BadgeRecord(id: id, earnedAt: .now))
        Haptics.success()
        showToast(profile.coach.badgeToast("\(badge.emoji) \(badge.title)"))
    }

    func evaluateBadges() {
        migrateBadgeIDs()
        if !data.foods.isEmpty { award("first-bite") }
        if data.foods.contains(where: { $0.source == .photo }) { award("picture-perfect") }
        if data.foods.contains(where: { $0.source == .barcode }) { award("scan-star") }
        let s = streak
        if s >= 3 { award("three-in-a-row") }
        if s >= 7 { award("full-week") }
        if s >= 30 { award("thirty-strong") }
        if data.foods.count >= 100 { award("food-explorer") }
        if !data.weights.isEmpty { award("checking-in") }
        let goal = profile.waterGoalMl
        let byDay = Dictionary(grouping: data.water, by: \.day).mapValues { $0.reduce(0) { $0 + $1.ml } }
        if byDay.values.filter({ $0 >= goal }).count >= 7 { award("well-watered") }
        let ranks = StrengthRanks.lifts(store: self)
        if ranks.contains(where: { $0.tier.rawValue >= RankTier.gold.rawValue }) { award("rank_gold") }
        if ranks.contains(where: { $0.tier == .diamond }) { award("rank_diamond") }
    }

    // MARK: - Reset

    func deleteEverything() {
        data = AppData()
        saveNow()
    }
}

// MARK: - Badge catalog

struct Badge: Identifiable {
    let id: String
    let emoji: String
    let title: String
    let hint: String

    static let all: [Badge] = [
        Badge(id: "first-bite", emoji: "🍽️", title: "First bite", hint: "Log your first food"),
        Badge(id: "picture-perfect", emoji: "📸", title: "Picture perfect", hint: "Log food with a photo"),
        Badge(id: "scan-star", emoji: "📦", title: "Scan star", hint: "Scan your first barcode"),
        Badge(id: "three-in-a-row", emoji: "🌱", title: "Three in a row", hint: "Reach a 3-day streak"),
        Badge(id: "full-week", emoji: "🔥", title: "A full week", hint: "Reach a 7-day streak"),
        Badge(id: "thirty-strong", emoji: "🏆", title: "Thirty strong", hint: "Reach a 30-day streak"),
        Badge(id: "food-explorer", emoji: "🌟", title: "Food explorer", hint: "Log 100 foods"),
        Badge(id: "checking-in", emoji: "⚖️", title: "Checking in", hint: "Log your first weight"),
        Badge(id: "well-watered", emoji: "💧", title: "Well watered", hint: "Hit your water goal on 7 days"),
        Badge(id: "off-and-running", emoji: "👟", title: "Off and running", hint: "Finish your first run"),
        Badge(id: "5k-finisher", emoji: "🏃", title: "5K finisher", hint: "Run 5 km in one go"),
        Badge(id: "10k-finisher", emoji: "🎽", title: "10K finisher", hint: "Run 10 km in one go"),
        Badge(id: "long-haul", emoji: "🛣️", title: "Long haul", hint: "Run 50 mi / 80 km in total"),
        Badge(id: "rank_gold", emoji: "🥇", title: "Gold strength", hint: "Reach Gold on any lift"),
        Badge(id: "rank_diamond", emoji: "💎", title: "Diamond strength", hint: "Reach Diamond on any lift"),
    ]
}
