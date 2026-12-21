import Foundation

// Pure, rule-based maths (no AI, no I/O) so it costs nothing per user and is easy to test.

// MARK: - Daily score

nonisolated enum ScoreEngine {
    struct Input: Sendable, Equatable {
        var day: String
        var caloriesEaten: Double
        var calorieTarget: Double
        var proteinEaten: Double
        var proteinTarget: Double
        var anyFoodLogged: Bool
        /// The plan has a training day today.
        var trainingPlanned: Bool
        /// A workout or run was logged today.
        var trained: Bool
        var sleepHours: Double?
        var sleepGoal: Double
        /// A rest day (no training) in the last 7 days, including today.
        var restDayThisWeek: Bool
        var recoveryHabitsDone: Int
        var recoveryHabitsTotal: Int
        var habitsDone: Int
        var habitsTotal: Int
    }

    static func score(_ i: Input) -> DailyScore {
        DailyScore(day: i.day, parts: [nutrition(i), exercise(i), sleep(i), recovery(i), habits(i)])
    }

    // Nutrition 30: calories within ±10% → 18 (±20% → 9), protein target → 12 (pro-rata).
    static func nutrition(_ i: Input) -> ScorePart {
        guard i.anyFoodLogged, i.calorieTarget > 0 else {
            return ScorePart(key: "nutrition", title: "Nutrition", points: 0, maxPoints: 30, reason: "No food logged yet today.")
        }
        let off = abs(i.caloriesEaten - i.calorieTarget) / i.calorieTarget
        let calPts = off <= 0.10 ? 18 : (off <= 0.20 ? 9 : 0)
        let proteinShare = i.proteinTarget > 0 ? min(1, i.proteinEaten / i.proteinTarget) : 0
        let proPts = proteinShare >= 0.9 ? 12 : Int((proteinShare * 12).rounded(.down))
        let calText = off <= 0.10 ? "Calories on target" : (i.caloriesEaten < i.calorieTarget ? "Under calorie target" : "Over calorie target")
        let proText = proteinShare >= 0.9 ? "protein hit" : "protein at \(Int(proteinShare * 100))%"
        return ScorePart(key: "nutrition", title: "Nutrition", points: calPts + proPts, maxPoints: 30, reason: "\(calText), \(proText).")
    }

    // Exercise 20: planned workout/run done, or a rest day respected.
    static func exercise(_ i: Input) -> ScorePart {
        if i.trained {
            return ScorePart(key: "exercise", title: "Exercise", points: 20, maxPoints: 20, reason: "Training done today.")
        }
        if !i.trainingPlanned {
            return ScorePart(key: "exercise", title: "Exercise", points: 20, maxPoints: 20, reason: "Rest day respected.")
        }
        return ScorePart(key: "exercise", title: "Exercise", points: 0, maxPoints: 20, reason: "Today's planned workout isn't done yet.")
    }

    // Sleep 20: pro-rata to the sleep goal; full within 30 min of it.
    static func sleep(_ i: Input) -> ScorePart {
        guard let h = i.sleepHours, h > 0 else {
            return ScorePart(key: "sleep", title: "Sleep", points: 0, maxPoints: 20, reason: "No sleep logged for last night.")
        }
        let goal = max(1, i.sleepGoal)
        let pts = h >= goal - 0.5 ? 20 : Int((min(1, h / goal) * 20).rounded(.down))
        let hText = h.formatted(.number.precision(.fractionLength(0...1)))
        return ScorePart(key: "sleep", title: "Sleep", points: pts, maxPoints: 20,
                         reason: pts == 20 ? "\(hText) h — right on your goal." : "\(hText) h of your \(goal.formatted()) h goal.")
    }

    // Recovery 15: 5 for a rest day this week + 10 for recovery habits (sauna, stretch…).
    static func recovery(_ i: Input) -> ScorePart {
        let rest = i.restDayThisWeek ? 5 : 0
        let habitPts: Int
        if i.recoveryHabitsTotal == 0 {
            habitPts = 0
        } else {
            habitPts = Int((Double(i.recoveryHabitsDone) / Double(i.recoveryHabitsTotal) * 10).rounded(.down))
        }
        var bits: [String] = [i.restDayThisWeek ? "Rest day this week" : "No rest day this week"]
        if i.recoveryHabitsTotal > 0 {
            bits.append("\(i.recoveryHabitsDone)/\(i.recoveryHabitsTotal) recovery habits")
        } else {
            bits.append("no recovery habits tracked")
        }
        return ScorePart(key: "recovery", title: "Recovery", points: rest + habitPts, maxPoints: 15, reason: bits.joined(separator: ", ") + ".")
    }

    // Habits 15: share of today's habits done.
    static func habits(_ i: Input) -> ScorePart {
        guard i.habitsTotal > 0 else {
            return ScorePart(key: "habits", title: "Habits", points: 0, maxPoints: 15, reason: "Pick habits to track in Settings.")
        }
        let pts = Int((Double(i.habitsDone) / Double(i.habitsTotal) * 15).rounded(.down))
        return ScorePart(key: "habits", title: "Habits", points: pts, maxPoints: 15, reason: "\(i.habitsDone) of \(i.habitsTotal) done today.")
    }

    /// Up to 3 concrete actions toward 90, biggest gain first. Written by rules, not AI.
    static func actions(_ i: Input, toReach goal: Int = 90) -> [ScoreAction] {
        let s = score(i)
        guard s.total < goal else { return [] }
        var out: [ScoreAction] = []
        for part in s.parts where part.points < part.maxPoints {
            let gain = part.maxPoints - part.points
            switch part.key {
            case "nutrition":
                if !i.anyFoodLogged {
                    out.append(ScoreAction(title: "Log your meals today", points: gain))
                } else if i.proteinEaten < i.proteinTarget * 0.9 {
                    let need = Int((i.proteinTarget * 0.9 - i.proteinEaten).rounded(.up))
                    out.append(ScoreAction(title: "Eat \(need)g more protein", points: min(gain, 12 - min(12, part.points))))
                } else {
                    out.append(ScoreAction(title: "Land within 10% of your calorie target", points: gain))
                }
            case "exercise":
                out.append(ScoreAction(title: "Finish today's workout", points: gain))
            case "sleep":
                out.append(ScoreAction(title: i.sleepHours == nil ? "Log last night's sleep" : "Get to bed earlier tonight", points: gain))
            case "recovery":
                if i.recoveryHabitsTotal > i.recoveryHabitsDone {
                    out.append(ScoreAction(title: "Do a recovery habit (stretch or sauna)", points: min(gain, 10)))
                }
            case "habits":
                let left = i.habitsTotal - i.habitsDone
                if left > 0 {
                    out.append(ScoreAction(title: "Check off \(left) more habit\(left == 1 ? "" : "s")", points: gain))
                }
            default: break
            }
        }
        return Array(out.filter { $0.points > 0 }.sorted { $0.points > $1.points }.prefix(3))
    }
}

// MARK: - Goal projection

nonisolated enum GoalProjection {
    static let kcalPerKg = 7700.0
    static let minSpanDays = 14.0
    /// Recent weigh-ins count more: weight halves every 14 days back.
    static let halfLifeDays = 14.0

    struct Trend: Sendable, Equatable {
        /// kg per day (negative = losing).
        var slopePerDay: Double
        /// Fitted weight today.
        var currentKg: Double
    }

    /// Weighted least-squares trend. Nil until there are ≥3 weigh-ins spanning ≥14 days.
    static func trend(_ entries: [WeightEntry], now: Date = .now) -> Trend? {
        let sorted = entries.sorted { $0.date < $1.date }
        guard sorted.count >= 3, let first = sorted.first, let last = sorted.last,
              last.date.timeIntervalSince(first.date) / 86_400 >= minSpanDays else { return nil }
        let xs = sorted.map { $0.date.timeIntervalSince(now) / 86_400 } // days, ≤ 0
        let ys = sorted.map(\.kg)
        let ws = xs.map { pow(0.5, -$0 / halfLifeDays) }
        let sw = ws.reduce(0, +)
        let mx = zip(ws, xs).reduce(0) { $0 + $1.0 * $1.1 } / sw
        let my = zip(ws, ys).reduce(0) { $0 + $1.0 * $1.1 } / sw
        var num = 0.0, den = 0.0
        for k in xs.indices {
            num += ws[k] * (xs[k] - mx) * (ys[k] - my)
            den += ws[k] * (xs[k] - mx) * (xs[k] - mx)
        }
        guard den > 0 else { return nil }
        let slope = num / den
        return Trend(slopePerDay: slope, currentKg: my - slope * mx)
    }

    /// Date the trend reaches the target, or nil if moving away / flat.
    static func projectedDate(trend: Trend, targetKg: Double, now: Date = .now) -> Date? {
        let gap = targetKg - trend.currentKg
        if abs(gap) < 0.1 { return now }
        guard trend.slopePerDay != 0, gap / trend.slopePerDay > 0 else { return nil }
        let days = gap / trend.slopePerDay
        guard days < 3650 else { return nil }
        return Calendar.current.date(byAdding: .day, value: Int(days.rounded(.up)), to: now)
    }

    struct DatePlan: Sendable, Equatable {
        var daysLeft: Int
        /// Where the current trend lands by the date (nil without a trend).
        var onPaceKg: Double?
        /// Daily calories needed, clamped to safe limits.
        var dailyCalories: Double
        /// True when hitting the date would need an unsafe pace or intake.
        var unsafe: Bool
        /// A later, safe date when `unsafe`.
        var saferDate: Date?
    }

    /// Plan for a dated goal. Safe = never below 1,200 (women) / 1,500 (men) and ≤1% body weight a week.
    static func plan(goal: DateGoal, currentKg: Double, tdee: Double, sex: Sex, trend: Trend?, now: Date = .now) -> DatePlan {
        let cal = Calendar.current
        let days = max(1, cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: goal.date)).day ?? 1)
        let onPace = trend.map { $0.currentKg + $0.slopePerDay * Double(days) }
        let toLose = currentKg - goal.targetKg
        let floor = TargetMath.minCalories(for: sex)

        guard toLose > 0 else {
            // Gaining or already there: eat around maintenance (+ a small surplus if gaining).
            let kcal = toLose < 0 ? tdee + min(300, -toLose * kcalPerKg / Double(days)) : tdee
            return DatePlan(daysLeft: days, onPaceKg: onPace, dailyCalories: min(TargetMath.maxCalories, max(floor, kcal)).rounded(), unsafe: false, saferDate: nil)
        }
        let rawDeficit = toLose * kcalPerKg / Double(days)
        let maxDeficit = TargetMath.maxDailyDeficit(kg: currentKg)
        let needed = tdee - rawDeficit
        let unsafe = rawDeficit > maxDeficit || needed < floor
        let safeDeficit = min(maxDeficit, max(0, tdee - floor))
        let calories = min(TargetMath.maxCalories, max(floor, tdee - min(rawDeficit, safeDeficit))).rounded()
        var safer: Date? = nil
        if unsafe, safeDeficit > 0 {
            let safeDays = Int((toLose * kcalPerKg / safeDeficit).rounded(.up))
            safer = cal.date(byAdding: .day, value: safeDays, to: now)
        }
        return DatePlan(daysLeft: days, onPaceKg: onPace, dailyCalories: calories, unsafe: unsafe, saferDate: safer)
    }
}

// MARK: - Habit streaks

nonisolated enum HabitStreaks {
    /// Daily habits: consecutive days done ending today (or yesterday if today isn't done yet).
    /// Weekly habits: consecutive Mon–Sun weeks that met the target, counting the current week only once it's met.
    static func streak(for habit: Habit, logs: [HabitLog], today: Date = .now, calendar: Calendar = isoCalendar) -> Int {
        let days = Set(logs.filter { $0.habitId == habit.id }.map(\.day))
        switch habit.cadence {
        case .daily:
            var d = today
            if !days.contains(DayKey.key(d)) { d = calendar.date(byAdding: .day, value: -1, to: d) ?? d }
            var n = 0
            while days.contains(DayKey.key(d)) {
                n += 1
                d = calendar.date(byAdding: .day, value: -1, to: d) ?? d
            }
            return n
        case .weekly(let times):
            func count(weekOf date: Date) -> Int {
                guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
                return days.compactMap(DayKey.date).filter { interval.contains($0) }.count
            }
            var week = today
            var n = 0
            if count(weekOf: week) >= times { n += 1 }
            week = calendar.date(byAdding: .weekOfYear, value: -1, to: week) ?? week
            while count(weekOf: week) >= times {
                n += 1
                week = calendar.date(byAdding: .weekOfYear, value: -1, to: week) ?? week
            }
            return n
        }
    }

    static var isoCalendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        return c
    }
}
