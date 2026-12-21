import SwiftUI
import Foundation

// MARK: - Weekday helpers (1 = Mon … 7 = Sun)

nonisolated enum TrainWeekday {
    static let short = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let full = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    static func shortName(_ weekday: Int) -> String { short[max(0, min(6, weekday - 1))] }
    static func fullName(_ weekday: Int) -> String { full[max(0, min(6, weekday - 1))] }

    static var today: Int {
        let w = Calendar.current.component(.weekday, from: .now) // Sun = 1 … Sat = 7
        return ((w + 5) % 7) + 1
    }

    static func isToday(_ weekday: Int) -> Bool { weekday == today }
}

// MARK: - Exercise library

nonisolated struct TrainExerciseDef: Identifiable, Sendable, Hashable {
    var id: String { name }
    let name: String
    let muscle: String
    let equipment: String
    let defaultReps: String
    let restSeconds: Int
    let timed: Bool

    init(_ name: String, _ muscle: String, _ equipment: String, reps: String = "8-12", rest: Int = 60, timed: Bool = false) {
        self.name = name; self.muscle = muscle; self.equipment = equipment
        self.defaultReps = reps; self.restSeconds = rest; self.timed = timed
    }

    func makePlanExercise() -> PlanExercise {
        PlanExercise(name: name, sets: 3, reps: defaultReps, restSeconds: restSeconds, cue: "")
    }
}

nonisolated enum TrainLibrary {
    static let all: [TrainExerciseDef] = [
        TrainExerciseDef("Back Squat", "Legs", "Barbell", reps: "5-8", rest: 120),
        TrainExerciseDef("Front Squat", "Legs", "Barbell", reps: "6-10", rest: 90),
        TrainExerciseDef("Goblet Squat", "Legs", "Dumbbell", reps: "10-15", rest: 60),
        TrainExerciseDef("Leg Press", "Legs", "Machine", reps: "10-15", rest: 90),
        TrainExerciseDef("Walking Lunge", "Legs", "Dumbbell", reps: "10 each", rest: 60),
        TrainExerciseDef("Bulgarian Split Squat", "Legs", "Dumbbell", reps: "8 each", rest: 60),
        TrainExerciseDef("Step-up", "Legs", "Dumbbell", reps: "10 each", rest: 60),
        TrainExerciseDef("Deadlift", "Legs", "Barbell", reps: "3-6", rest: 180),
        TrainExerciseDef("Romanian Deadlift", "Legs", "Barbell", reps: "8-12", rest: 90),
        TrainExerciseDef("Hip Thrust", "Legs", "Barbell", reps: "8-12", rest: 90),
        TrainExerciseDef("Glute Bridge", "Legs", "Bodyweight", reps: "15-20", rest: 45),
        TrainExerciseDef("Leg Curl", "Legs", "Machine", reps: "10-15", rest: 60),
        TrainExerciseDef("Leg Extension", "Legs", "Machine", reps: "10-15", rest: 60),
        TrainExerciseDef("Calf Raise", "Legs", "Machine", reps: "12-20", rest: 45),
        TrainExerciseDef("Bench Press", "Chest", "Barbell", reps: "6-10", rest: 90),
        TrainExerciseDef("Incline Bench Press", "Chest", "Barbell", reps: "8-10", rest: 90),
        TrainExerciseDef("Dumbbell Bench Press", "Chest", "Dumbbell", reps: "8-12", rest: 60),
        TrainExerciseDef("Incline Dumbbell Press", "Chest", "Dumbbell", reps: "8-12", rest: 60),
        TrainExerciseDef("Push-up", "Chest", "Bodyweight", reps: "10-20", rest: 60),
        TrainExerciseDef("Chest Fly", "Chest", "Dumbbell", reps: "10-15", rest: 60),
        TrainExerciseDef("Dip", "Chest", "Bodyweight", reps: "8-15", rest: 60),
        TrainExerciseDef("Overhead Press", "Shoulders", "Barbell", reps: "6-10", rest: 90),
        TrainExerciseDef("Dumbbell Shoulder Press", "Shoulders", "Dumbbell", reps: "8-12", rest: 60),
        TrainExerciseDef("Lateral Raise", "Shoulders", "Dumbbell", reps: "12-20", rest: 45),
        TrainExerciseDef("Front Raise", "Shoulders", "Dumbbell", reps: "12-15", rest: 45),
        TrainExerciseDef("Rear Delt Fly", "Shoulders", "Dumbbell", reps: "12-15", rest: 45),
        TrainExerciseDef("Face Pull", "Shoulders", "Cable", reps: "12-15", rest: 45),
        TrainExerciseDef("Pull-up", "Back", "Bodyweight", reps: "5-10", rest: 90),
        TrainExerciseDef("Chin-up", "Back", "Bodyweight", reps: "5-10", rest: 90),
        TrainExerciseDef("Lat Pulldown", "Back", "Cable", reps: "8-12", rest: 60),
        TrainExerciseDef("Barbell Row", "Back", "Barbell", reps: "8-12", rest: 90),
        TrainExerciseDef("Dumbbell Row", "Back", "Dumbbell", reps: "8-12", rest: 60),
        TrainExerciseDef("Seated Cable Row", "Back", "Cable", reps: "10-15", rest: 60),
        TrainExerciseDef("Inverted Row", "Back", "Bodyweight", reps: "10-15", rest: 60),
        TrainExerciseDef("Barbell Curl", "Arms", "Barbell", reps: "8-12", rest: 60),
        TrainExerciseDef("Dumbbell Curl", "Arms", "Dumbbell", reps: "8-12", rest: 45),
        TrainExerciseDef("Hammer Curl", "Arms", "Dumbbell", reps: "10-15", rest: 45),
        TrainExerciseDef("Triceps Pushdown", "Arms", "Cable", reps: "10-15", rest: 60),
        TrainExerciseDef("Skull Crusher", "Arms", "Barbell", reps: "8-12", rest: 60),
        TrainExerciseDef("Overhead Triceps Extension", "Arms", "Dumbbell", reps: "10-15", rest: 60),
        TrainExerciseDef("Plank", "Core", "Bodyweight", reps: "45s", rest: 45, timed: true),
        TrainExerciseDef("Side Plank", "Core", "Bodyweight", reps: "30s", rest: 45, timed: true),
        TrainExerciseDef("Crunch", "Core", "Bodyweight", reps: "15-20", rest: 45),
        TrainExerciseDef("Hanging Leg Raise", "Core", "Bodyweight", reps: "10-15", rest: 60),
        TrainExerciseDef("Russian Twist", "Core", "Dumbbell", reps: "16 each", rest: 45),
        TrainExerciseDef("Dead Bug", "Core", "Bodyweight", reps: "10 each", rest: 45),
        TrainExerciseDef("Mountain Climber", "Core", "Bodyweight", reps: "30s", rest: 45, timed: true),
        TrainExerciseDef("Kettlebell Swing", "Full body", "Kettlebell", reps: "15-20", rest: 60),
        TrainExerciseDef("Farmer's Carry", "Full body", "Dumbbell", reps: "40m", rest: 90),
        TrainExerciseDef("Burpee", "Full body", "Bodyweight", reps: "10-15", rest: 60),
        TrainExerciseDef("Jump Squat", "Legs", "Bodyweight", reps: "10-15", rest: 60),
        TrainExerciseDef("Box Jump", "Legs", "Bodyweight", reps: "6-10", rest: 60),
        TrainExerciseDef("Bodyweight Squat", "Legs", "Bodyweight", reps: "15-25", rest: 45),
        TrainExerciseDef("Wall Sit", "Legs", "Bodyweight", reps: "45s", rest: 45, timed: true),
    ]

    static var groups: [(muscle: String, items: [TrainExerciseDef])] {
        let by = Dictionary(grouping: all, by: \.muscle)
        return by.keys.sorted().map { (muscle: $0, items: by[$0]!.sorted { $0.name < $1.name }) }
    }

    static func search(_ query: String) -> [TrainExerciseDef] {
        let words = query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard !words.isEmpty else { return all }
        return all.filter { d in
            let hay = "\(d.name) \(d.muscle) \(d.equipment)".lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
    }

    static func def(for name: String) -> TrainExerciseDef? {
        all.first { $0.name.lowercased() == name.lowercased() }
    }

    static func isTimed(reps: String, fallbackName: String = "") -> Bool {
        if let d = def(for: fallbackName), d.timed { return true }
        return TrainReps.parse(reps).timed
    }
}

// MARK: - Reps parsing

nonisolated enum TrainReps {
    /// ("8-10" -> (8,10)), ("45s" -> (45,45) timed), ("10 each" -> (10,10))
    static func parse(_ raw: String) -> (min: Int, max: Int, timed: Bool) {
        let r = raw.lowercased().trimmingCharacters(in: .whitespaces)
        let firstToken = r.split(separator: " ").first.map(String.init) ?? r
        let timed = firstToken.hasSuffix("s") && Int(firstToken.dropLast()) != nil
        let nums = firstToken.split(separator: "-").compactMap { Int($0.filter { $0.isNumber }) }
        if nums.count >= 2 { return (min(nums[0], nums[1]), max(nums[0], nums[1]), false) }
        let n = nums.first ?? 10
        return (n, n, timed)
    }

    static func targetSeconds(_ raw: String) -> Int { parse(raw).max }
    static func targetRepsUpper(_ raw: String) -> Int { parse(raw).max }
}

// MARK: - Store helpers for Train

extension OmniStore {
    var trainTodayWeekday: Int { TrainWeekday.today }

    func planDay(for weekday: Int) -> PlanDay? {
        data.plan?.days.first { $0.weekday == weekday }
    }

    var todayPlanDay: PlanDay? { planDay(for: trainTodayWeekday) }

    /// Most recent logged exercise with the same name (case-insensitive).
    func lastLoggedExercise(named name: String) -> LoggedExercise? {
        let needle = name.lowercased().trimmingCharacters(in: .whitespaces)
        for w in data.workouts.sorted(by: { $0.date > $1.date }) {
            if let ex = w.exercises.first(where: { $0.name.lowercased().trimmingCharacters(in: .whitespaces) == needle }) {
                return ex
            }
        }
        return nil
    }

    func lastLoggedExerciseBeforeCurrent(named name: String) -> LoggedExercise? { lastLoggedExercise(named: name) }

    /// Best est. 1RM per exercise name (display name kept from the best set).
    struct TrainPB: Identifiable {
        var id: String { name.lowercased() }
        let name: String
        let bestKg: Double
        let bestReps: Int
        let date: Date
    }

    var personalBests: [TrainPB] {
        var best: [String: TrainPB] = [:]
        for w in data.workouts {
            for ex in w.exercises {
                for s in ex.sets where s.done && s.weightKg > 0 && s.seconds == nil {
                    let v = StrengthRanks.oneRepMax(weightKg: s.weightKg, reps: s.reps)
                    let key = ex.name.lowercased()
                    if let old = best[key], old.bestKg >= v { continue }
                    best[key] = TrainPB(name: ex.name, bestKg: v, bestReps: s.reps, date: w.date)
                }
            }
        }
        return best.values.sorted { $0.date > $1.date }
    }

    func previousBestKg(forExercise name: String) -> Double? {
        personalBests.first { $0.name.lowercased() == name.lowercased().trimmingCharacters(in: .whitespaces) }?.bestKg
    }

    static func volumeKg(of workout: WorkoutLog) -> Double {
        workout.exercises.flatMap(\.sets).filter(\.done).reduce(0) { $0 + $1.weightKg * Double(max($1.reps, 0)) }
    }

    static func doneSets(of workout: WorkoutLog) -> Int {
        workout.exercises.flatMap(\.sets).filter(\.done).count
    }

    static func durationLabel(_ seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        if m >= 60 { return "\(m / 60)h \(m % 60)m" }
        if m == 0 { return "\(s)s" }
        return "\(m):\(String(format: "%02d", s))"
    }

    static func clockLabel(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        if h > 0 { return "\(h):\(String(format: "%02d", m)):\(String(format: "%02d", s))" }
        return "\(m):\(String(format: "%02d", s))"
    }
}

// MARK: - Progressive overload suggestion

nonisolated struct TrainOverload: Sendable, Equatable {
    let label: String          // "+5 lb", "+2.5 kg", "+1 rep", "+5 sec"
    let detail: String
    let addKg: Double          // weight increment in kg (0 for reps/timed)
    let addReps: Int
    let addSeconds: Int

    static func suggestion(last: LoggedExercise, units: Units) -> TrainOverload? {
        let done = last.sets.filter(\.done)
        guard !done.isEmpty else { return nil }
        let parsed = TrainReps.parse(last.targetReps)
        let timed = parsed.timed || done.first?.seconds != nil

        guard done.count >= max(1, last.targetSets) else { return nil }
        let hitAll: Bool
        if timed {
            hitAll = done.allSatisfy { ($0.seconds ?? 0) >= parsed.min }
        } else {
            hitAll = done.allSatisfy { $0.reps >= parsed.min }
        }
        guard hitAll else { return nil }

        if timed {
            return TrainOverload(label: "+5 sec", detail: "You held every set last time — try 5 seconds longer.", addKg: 0, addReps: 0, addSeconds: 5)
        }
        let weightKg = done.map(\.weightKg).max() ?? 0
        if weightKg <= 0 {
            return TrainOverload(label: "+1 rep", detail: "You hit every set bodyweight — add one more rep.", addKg: 0, addReps: 1, addSeconds: 0)
        }
        switch units {
        case .imperial:
            let lb = UnitFormat.weightValue(weightKg, .imperial)
            let addLb: Double = lb >= 50 ? 5 : 2.5
            let addKg = UnitFormat.kg(from: addLb, .imperial)
            return TrainOverload(label: "+\(TrainFormat.trim(addLb)) lb", detail: "You hit every set last time — try \(TrainFormat.trim(addLb)) lb more.", addKg: addKg, addReps: 0, addSeconds: 0)
        case .metric:
            let addKg: Double = weightKg >= 22.5 ? 2.5 : 1.25
            return TrainOverload(label: "+\(TrainFormat.trim(addKg)) kg", detail: "You hit every set last time — try \(TrainFormat.trim(addKg)) kg more.", addKg: addKg, addReps: 0, addSeconds: 0)
        }
    }
}

nonisolated enum TrainFormat {
    static func trim(_ v: Double) -> String {
        v == v.rounded() ? "\(Int(v))" : "\(v)"
    }
    /// Round a kg amount needed up to the next 5 lb / 2.5 kg step in user units, returned in user units.
    static func roundedUpInUserUnits(kg: Double, units: Units) -> Double {
        switch units {
        case .imperial:
            let lb = UnitFormat.weightValue(kg, .imperial)
            return (ceil(lb / 5) * 5).rounded()
        case .metric:
            return (ceil(kg / 2.5) * 2.5)
        }
    }
}
