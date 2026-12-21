import Foundation

// Models for the sections served by the data layer (`OmniData`).
// Shapes mirror the web app's tables so a Supabase source can decode them directly later:
// habits, habit_logs, score_days, runs, friends, feed, challenges, physique check-ins, goals.

// MARK: - Habits

nonisolated enum HabitCadence: Codable, Sendable, Equatable, Hashable {
    case daily
    case weekly(times: Int)

    var label: String {
        switch self {
        case .daily: "Daily"
        case .weekly(let t): "\(t)× a week"
        }
    }
}

nonisolated struct Habit: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var emoji: String
    var cadence: HabitCadence = .daily
    /// Optional amount, e.g. "8 glasses" or "20 min".
    var amount: String? = nil
    /// Counts toward the Recovery part of the daily score (sauna, stretch, cold plunge…).
    var isRecovery: Bool = false
}

nonisolated struct HabitLog: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var habitId: UUID
    /// yyyy-MM-dd
    var day: String
}

/// Preset habits offered when adding one.
nonisolated enum HabitPresets {
    static let all: [Habit] = [
        Habit(name: "Water", emoji: "💧", amount: "8 glasses"),
        Habit(name: "Sauna", emoji: "🧖", cadence: .weekly(times: 3), amount: "20 min", isRecovery: true),
        Habit(name: "Creatine", emoji: "💊", amount: "5 g"),
        Habit(name: "Stretch", emoji: "🧘", amount: "10 min", isRecovery: true),
        Habit(name: "Cold plunge", emoji: "🧊", cadence: .weekly(times: 2), amount: "3 min", isRecovery: true),
        Habit(name: "Reading", emoji: "📖", amount: "20 min"),
        Habit(name: "Steps", emoji: "👟", amount: "8,000"),
        Habit(name: "No alcohol", emoji: "🚫"),
        Habit(name: "Sleep by 11", emoji: "🌙"),
    ]
}

// MARK: - Score

nonisolated struct ScorePart: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: String { key }
    var key: String
    var title: String
    var points: Int
    var maxPoints: Int
    var reason: String
}

nonisolated struct DailyScore: Codable, Sendable, Equatable, Hashable {
    var day: String
    var parts: [ScorePart]
    var total: Int { parts.reduce(0) { $0 + $1.points } }
}

nonisolated struct ScoreAction: Sendable, Identifiable, Equatable, Hashable {
    var id: String { title }
    var title: String
    var points: Int
}

// MARK: - Runs

nonisolated struct RunRecord: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var date: Date
    var miles: Double
    var durationSeconds: Int
    /// Exact distance in metres (nil for older records: derived from `miles`).
    var distanceM: Double? = nil
    /// Cumulative distance / moving time, thinned. Splits and best efforts are computed from it.
    var series: [RunSample]? = nil
    /// Route for the map. Already trimmed when "Hide the start and end of my routes" was on.
    var route: [RunCoord]? = nil
    /// "gps", "manual" or "gpx".
    var source: String? = nil

    var meters: Double { distanceM ?? miles * RunRules.mileM }

    /// Seconds per mile.
    var pace: Double { miles > 0 ? Double(durationSeconds) / miles : 0 }
}

// MARK: - Friends & competition

nonisolated struct Friend: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var username: String
    var hue: Double
    var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }
}

nonisolated enum FeedKind: String, Codable, Sendable {
    case pr, workout, run, rankUp, goal

    var icon: String {
        switch self {
        case .pr: "trophy.fill"
        case .workout: "dumbbell.fill"
        case .run: "figure.run"
        case .rankUp: "arrow.up.circle.fill"
        case .goal: "flag.checkered"
        }
    }
}

nonisolated struct FeedItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var friend: Friend
    var kind: FeedKind
    var title: String
    var date: Date
    var plusOnes: Int
    var plusOnedByMe: Bool = false
}

nonisolated enum ChallengeMetric: String, Codable, Sendable {
    case liftRatio, miles, workouts

    func format(_ v: Double) -> String {
        switch self {
        case .liftRatio: "\(v.formatted(.number.precision(.fractionLength(2))))×"
        case .miles: "\(v.formatted(.number.precision(.fractionLength(1)))) mi"
        case .workouts: "\(Int(v))"
        }
    }
}

nonisolated struct ChallengeEntry: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var hue: Double
    var value: Double
    var isMe: Bool = false
}

nonisolated struct Challenge: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var title: String
    var metric: ChallengeMetric
    var endsOn: Date
    var entries: [ChallengeEntry]

    var ranked: [ChallengeEntry] { entries.sorted { $0.value > $1.value } }
}

nonisolated enum ActivityVisibility: String, Codable, Sendable, CaseIterable {
    case friends, onlyMe
    var title: String { self == .friends ? "Friends" : "Only me" }
}

nonisolated struct PrivacySettings: Codable, Sendable, Equatable {
    var activity: ActivityVisibility = .friends
    /// Off by default.
    var shareGoalWeight = false
}

// MARK: - Physique check-ins

nonisolated struct PhysiqueRead: Codable, Sendable, Equatable, Hashable {
    var changes: String
    var developed: [String]
    var lagging: [String]
    var posture: String
    var suggestions: [String]
}

nonisolated struct PhysiqueCheckIn: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var date: Date
    /// Storage paths in the private bucket (empty in sample data).
    var photoPaths: [String] = []
    var read: PhysiqueRead?
}

// MARK: - Goals

nonisolated struct DateGoal: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var emoji: String = "🎯"
    var date: Date
    var targetKg: Double
}

nonisolated struct LiftGoal: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var lift: String
    var targetKg: Double
    var date: Date
}

// MARK: - Coach

nonisolated struct CoachNudge: Sendable, Equatable {
    var text: String
    var actionTitle: String
    var action: CoachAction
}

nonisolated enum CoachAction: Sendable, Equatable {
    case logFood, logWeight, startWorkout, openHabits
}
