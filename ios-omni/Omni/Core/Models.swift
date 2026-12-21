import Foundation

// MARK: - Profile enums

nonisolated enum Units: String, Codable, Sendable, CaseIterable {
    case imperial, metric

    static var localeDefault: Units {
        Locale.current.region?.identifier == "US" ? .imperial : .metric
    }
}

nonisolated enum Sex: String, Codable, Sendable, CaseIterable {
    case female, male
    var label: String { self == .female ? "Female" : "Male" }
    var emoji: String { self == .female ? "♀️" : "♂️" }
}

nonisolated enum ActivityLevel: String, Codable, Sendable, CaseIterable {
    case sitting, light, active, veryActive, superActive

    var factor: Double {
        switch self {
        case .sitting: 1.2
        case .light: 1.375
        case .active: 1.55
        case .veryActive: 1.725
        case .superActive: 1.9
        }
    }
    var title: String {
        switch self {
        case .sitting: "Mostly sitting"
        case .light: "A little active"
        case .active: "Active"
        case .veryActive: "Very active"
        case .superActive: "Super active"
        }
    }
    var hint: String {
        switch self {
        case .sitting: "Desk job, little exercise"
        case .light: "Light exercise 1–3 days a week"
        case .active: "Moderate exercise 3–5 days a week"
        case .veryActive: "Hard exercise 6–7 days a week"
        case .superActive: "Physical job or training twice a day"
        }
    }
    var emoji: String {
        switch self {
        case .sitting: "🪑"
        case .light: "🚶"
        case .active: "🚴"
        case .veryActive: "🏋️"
        case .superActive: "⚡️"
        }
    }
}

nonisolated enum Goal: String, Codable, Sendable, CaseIterable {
    case lose, maintain, gain
    var title: String {
        switch self {
        case .lose: "Lose weight"
        case .maintain: "Stay the same"
        case .gain: "Gain weight"
        }
    }
    var emoji: String {
        switch self {
        case .lose: "📉"
        case .maintain: "⚖️"
        case .gain: "💪"
        }
    }
}

nonisolated enum HealthAnswer: String, Codable, Sendable, CaseIterable {
    case yes, no, preferNot
    var label: String {
        switch self {
        case .yes: "Yes"
        case .no: "No"
        case .preferNot: "Prefer not to say"
        }
    }
}

nonisolated enum CoachStyle: String, Codable, Sendable, CaseIterable {
    case hype, calm, friendly, tough

    var name: String {
        switch self {
        case .hype: "Hype Coach"
        case .calm: "Calm and Smart"
        case .friendly: "Friendly Buddy"
        case .tough: "Tough Trainer"
        }
    }
    var emoji: String {
        switch self {
        case .hype: "🔥"
        case .calm: "🧘"
        case .friendly: "🤗"
        case .tough: "💪"
        }
    }
    var tagline: String {
        switch self {
        case .hype: "Loud, high-energy, all-in"
        case .calm: "Thoughtful, clear, steady"
        case .friendly: "Warm, kind, encouraging"
        case .tough: "Direct, no excuses"
        }
    }
    var sample: String {
        switch self {
        case .hype: "LET'S GOOO! That lunch was a W!"
        case .calm: "Nice choice. That keeps your energy steady."
        case .friendly: "Yum! Great job logging that, friend."
        case .tough: "Logged. Good. Now stay on track."
        }
    }
    /// Voice instructions for AI prompts.
    var voice: String {
        switch self {
        case .hype: "You are Hype Coach: short, loud, excited, all-in. Use at most one emoji."
        case .calm: "You are Calm and Smart: clear, gentle, thoughtful and steady."
        case .friendly: "You are Friendly Buddy: warm, casual, kind and encouraging."
        case .tough: "You are Tough Trainer: short and direct, no excuses, but never mean or shaming."
        }
    }

    func greeting(caloriesLeft: Double, over: Bool) -> String {
        if over {
            switch self {
            case .hype: return "Over today — no stress, we bounce back tomorrow!"
            case .calm: return "A little over today. One day doesn't define the trend."
            case .friendly: return "Went over a bit — that's okay, friend 💜"
            case .tough: return "Over target. Reset and tighten up tomorrow."
            }
        }
        switch self {
        case .hype: return caloriesLeft < 300 ? "Almost there, let's finish strong!" : "Let's crush today!"
        case .calm: return "Steady progress. You're doing well."
        case .tough: return "Stay on plan. Log everything."
        case .friendly: return "You've got this! 💜"
        }
    }

    func badgeToast(_ badge: String) -> String {
        switch self {
        case .hype: "\(badge) unlocked! LET'S GO! 🎉"
        case .calm: "\(badge) earned. Small steps add up."
        case .tough: "\(badge) earned. Keep showing up."
        case .friendly: "You earned \(badge)! Nice going, friend 💜"
        }
    }
}

nonisolated struct Targets: Codable, Sendable, Equatable {
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double

    static let fallback = Targets(calories: 2000, protein: 130, carbs: 220, fat: 62)
}

nonisolated struct Consent: Codable, Sendable, Equatable {
    var adult: Bool = false
    var terms: Bool = false
    var health: Bool = false
    var adultVersion: String = ""
    var termsVersion: String = ""
    var healthVersion: String = ""
    var acceptedAt: Date? = nil

    static let currentAdult = "2026-12-01"
    static let currentTerms = "2026-12-01"
    static let currentHealth = "2026-12-01"

    var isCurrent: Bool {
        adult && terms && health
            && adultVersion == Consent.currentAdult
            && termsVersion == Consent.currentTerms
            && healthVersion == Consent.currentHealth
    }
}

nonisolated struct UserProfile: Codable, Sendable, Equatable {
    var name: String = ""
    var units: Units = .localeDefault
    var age: Int = 30
    var sex: Sex = .female
    var heightCm: Double = 168
    var weightKg: Double = 70
    var activity: ActivityLevel = .light
    var goal: Goal = .maintain
    var pregnant: HealthAnswer = .no
    var medical: HealthAnswer = .no
    var eatingDisorder: HealthAnswer = .no
    var targets: Targets = .fallback
    var coach: CoachStyle = .friendly
    var isNight: Bool = true
    var waterGoalMl: Double = 2000
    var sleepGoalHours: Double = 8
    var targetWeightKg: Double? = nil
    var isPremium: Bool = false
    var referralCode: String = String(UUID().uuidString.prefix(6)).uppercased()

    var consent = Consent()
    var disclaimerAccepted = false
    var onboarded = false

    /// True if any health question was answered Yes.
    var healthCaution: Bool {
        pregnant == .yes || medical == .yes || eatingDisorder == .yes
    }

    var bmi: Double {
        let m = heightCm / 100
        return m > 0 ? weightKg / (m * m) : 0
    }

    var loseBlocked: Bool { healthCaution || bmi < 18.5 }
}

// MARK: - Food

nonisolated enum MealType: String, Codable, Sendable, CaseIterable, Identifiable {
    case breakfast, lunch, dinner, snacks
    var id: String { rawValue }
    var title: String {
        switch self {
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .dinner: "Dinner"
        case .snacks: "Snacks"
        }
    }
    var emoji: String {
        switch self {
        case .breakfast: "🌅"
        case .lunch: "🥗"
        case .dinner: "🍽️"
        case .snacks: "🍎"
        }
    }
    /// Before 11 breakfast, before 3pm lunch, before 9pm dinner, else snack.
    static func guess(for date: Date = .now) -> MealType {
        let h = Calendar.current.component(.hour, from: date)
        if h < 11 { return .breakfast }
        if h < 15 { return .lunch }
        if h < 21 { return .dinner }
        return .snacks
    }
}

nonisolated enum FoodSource: String, Codable, Sendable {
    case photo, barcode, text, saved, search
}

nonisolated struct FoodItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var name: String
    var serving: String
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    /// Set when the item came from a barcode scan.
    var barcode: String? = nil

    var hasNutrition: Bool { calories > 0 || protein > 0 || carbs > 0 || fat > 0 }
}

nonisolated struct FoodEntry: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var day: String
    var meal: MealType
    var item: FoodItem
    var source: FoodSource
}

nonisolated struct SavedFood: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    var item: FoodItem
    var favourite: Bool = true
    var barcode: String? = nil
}

nonisolated struct SavedMeal: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var items: [FoodItem]
    var calories: Double { items.reduce(0) { $0 + $1.calories } }
}

nonisolated struct WaterEntry: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var day: String
    var ml: Double
}

nonisolated struct WeightEntry: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var day: String
    var kg: Double
}

nonisolated struct SleepEntry: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    /// Day key of the wake-up morning.
    var day: String
    var bedtime: Date
    var wake: Date
    var quality: Int?

    var hours: Double {
        var interval = wake.timeIntervalSince(bedtime)
        if interval < 0 { interval += 24 * 3600 }
        return interval / 3600
    }
}

// MARK: - Training

nonisolated struct PlanExercise: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var name: String
    var sets: Int
    var reps: String          // "8-10" or "45s"
    var restSeconds: Int
    var cue: String
    var targetWeightKg: Double? = nil
}

nonisolated struct PlanDay: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id = UUID()
    /// 1 = Monday … 7 = Sunday
    var weekday: Int
    var title: String
    var focus: String
    var isRest: Bool
    var exercises: [PlanExercise]
}

nonisolated struct PlannedMeal: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var meal: String
    var name: String
    var serving: String
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
}

nonisolated struct MealPlanDay: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var weekday: Int
    var meals: [PlannedMeal]
}

nonisolated struct PlanAnswers: Codable, Sendable, Equatable {
    var goal: String = "Lose fat"
    var experience: String = "Beginner"
    var daysPerWeek: Int = 3
    var sessionMinutes: Int = 45
    var equipment: String = "Gym"
    var injuries: String = ""
    var diet: [String] = ["No preference"]
    var dislikes: String = ""
}

nonisolated struct WorkoutPlan: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    var createdAt = Date()
    var isAI: Bool
    var answers: PlanAnswers?
    var days: [PlanDay]
    var mealPlan: [MealPlanDay] = []
    var targets: Targets? = nil
}

nonisolated struct LoggedSet: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var reps: Int
    /// Stored in kg; 0 for bodyweight.
    var weightKg: Double
    /// For timed holds, seconds.
    var seconds: Int? = nil
    var done: Bool
}

nonisolated struct LoggedExercise: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var name: String
    var targetSets: Int
    var targetReps: String
    var restSeconds: Int
    var sets: [LoggedSet]
}

nonisolated struct WorkoutLog: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var day: String
    var title: String
    var durationSeconds: Int
    var exercises: [LoggedExercise]
}

// MARK: - Coach & badges

nonisolated struct BadgeRecord: Codable, Sendable, Equatable {
    var id: String
    var earnedAt: Date
}

nonisolated struct UsageCounters: Codable, Sendable, Equatable {
    var photoScansLifetime = 0
    /// Optional so older saved data still decodes.
    var aiPlansLifetime: Int? = nil
    /// day key → counts
    var daily: [String: [String: Int]] = [:]
}

// MARK: - Day keys

nonisolated enum DayKey {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ date: Date) -> String { formatter.string(from: date) }
    static func date(_ key: String) -> Date? { formatter.date(from: key) }
    static var today: String { key(.now) }
}
