import Foundation

/// Exact target math from the Omni spec.
nonisolated enum TargetMath {
    struct Result: Equatable, Sendable {
        var targets: Targets
        /// The goal actually applied (lose silently becomes maintain under caution).
        var effectiveGoal: Goal
        var bmr: Double
        var tdee: Double
        var minCalories: Double
        /// Why lose was blocked, if it was.
        var loseBlockedReason: String?
    }

    static func minCalories(for sex: Sex) -> Double { sex == .female ? 1200 : 1500 }
    static let maxCalories: Double = 6000

    /// Mifflin–St Jeor.
    static func bmr(kg: Double, cm: Double, age: Int, sex: Sex) -> Double {
        10 * kg + 6.25 * cm - 5 * Double(age) + (sex == .male ? 5 : -161)
    }

    /// ≈1% body weight per week, expressed per day.
    static func maxDailyDeficit(kg: Double) -> Double { kg * 0.01 * 7700 / 7 }

    static func bmi(kg: Double, cm: Double) -> Double {
        let m = cm / 100
        return m > 0 ? kg / (m * m) : 0
    }

    static func blockedReason(healthCaution: Bool, bmi: Double) -> String? {
        if healthCaution {
            return "Because of your health answers, Omni keeps you at maintenance. A doctor can help you set a safe weight-loss plan."
        }
        if bmi < 18.5 {
            return "Your BMI is under 18.5, so Omni won't set a weight-loss target. Talking to a doctor is a great next step."
        }
        return nil
    }

    static func compute(profile p: UserProfile) -> Result {
        compute(kg: p.weightKg, cm: p.heightCm, age: p.age, sex: p.sex, activity: p.activity, goal: p.goal, healthCaution: p.healthCaution)
    }

    static func compute(kg: Double, cm: Double, age: Int, sex: Sex, activity: ActivityLevel, goal: Goal, healthCaution: Bool) -> Result {
        let b = bmr(kg: kg, cm: cm, age: age, sex: sex)
        let tdee = b * activity.factor
        let bmiValue = bmi(kg: kg, cm: cm)
        let reason = goal == .lose ? blockedReason(healthCaution: healthCaution, bmi: bmiValue) : nil
        let effective: Goal = (goal == .lose && reason != nil) ? .maintain : goal

        var calories: Double
        switch effective {
        case .lose: calories = tdee - min(500, maxDailyDeficit(kg: kg))
        case .gain: calories = tdee + 300
        case .maintain: calories = tdee
        }
        let minC = minCalories(for: sex)
        calories = min(maxCalories, max(minC, calories)).rounded()

        return Result(
            targets: macros(calories: calories, kg: kg, goal: effective),
            effectiveGoal: effective,
            bmr: b,
            tdee: tdee,
            minCalories: minC,
            loseBlockedReason: reason
        )
    }

    /// Protein = kg × 1.8 (lose/gain) or × 1.6 (maintain); fat = 28% ÷ 9; carbs = remainder ÷ 4.
    static func macros(calories: Double, kg: Double, goal: Goal) -> Targets {
        let protein = (kg * (goal == .maintain ? 1.6 : 1.8)).rounded()
        let fat = (calories * 0.28 / 9).rounded()
        let carbs = max(0, (calories - protein * 4 - fat * 9) / 4).rounded()
        return Targets(calories: calories, protein: protein, carbs: carbs, fat: fat)
    }

    /// Clamp a user-typed calorie number. Returns the safe value and an explanation if it changed.
    static func clampCalories(_ value: Double, profile: UserProfile) -> (value: Double, note: String?) {
        let minC = minCalories(for: profile.sex)
        if value < minC {
            return (minC, "Omni keeps your daily calories at \(Int(minC).formatted()) or more so your plan stays safe.")
        }
        // Max 1%/week loss.
        let tdee = bmr(kg: profile.weightKg, cm: profile.heightCm, age: profile.age, sex: profile.sex) * profile.activity.factor
        let floor = max(minC, (tdee - maxDailyDeficit(kg: profile.weightKg)).rounded())
        if value < floor {
            return (floor, "That would lose more than 1% of your body weight a week, so Omni set it to \(Int(floor).formatted()).")
        }
        if profile.loseBlocked && value < tdee.rounded() {
            return (tdee.rounded(), "Omni keeps you at maintenance (\(Int(tdee.rounded()).formatted()) cal) because of your health answers or BMI.")
        }
        if value > maxCalories {
            return (maxCalories, "Omni caps daily calories at 6,000.")
        }
        return (value, nil)
    }
}

// MARK: - Unit formatting

nonisolated enum UnitFormat {
    static let lbPerKg = 2.20462
    static let cmPerInch = 2.54
    static let mlPerFlOz = 29.5735

    static func weight(_ kg: Double, _ units: Units, decimals: Int = 1) -> String {
        switch units {
        case .imperial: return "\((kg * lbPerKg).formatted(.number.precision(.fractionLength(0...decimals)))) lb"
        case .metric: return "\(kg.formatted(.number.precision(.fractionLength(0...decimals)))) kg"
        }
    }

    static func weightValue(_ kg: Double, _ units: Units) -> Double {
        units == .imperial ? kg * lbPerKg : kg
    }

    static func kg(from value: Double, _ units: Units) -> Double {
        units == .imperial ? value / lbPerKg : value
    }

    static func weightUnit(_ units: Units) -> String { units == .imperial ? "lb" : "kg" }

    static func height(_ cm: Double, _ units: Units) -> String {
        switch units {
        case .metric: return "\(Int(cm.rounded())) cm"
        case .imperial:
            let totalIn = Int((cm / cmPerInch).rounded())
            return "\(totalIn / 12)′ \(totalIn % 12)″"
        }
    }

    static func water(_ ml: Double, _ units: Units) -> String {
        switch units {
        case .metric: return "\(Int(ml.rounded()).formatted()) ml"
        case .imperial: return "\(Int((ml / mlPerFlOz).rounded())) fl oz"
        }
    }

    /// One glass: 250 ml / 8 fl oz.
    static func glassMl(_ units: Units) -> Double { units == .imperial ? 8 * mlPerFlOz : 250 }
    /// One bottle: 500 ml / ~16.9 fl oz.
    static func bottleMl(_ units: Units) -> Double { 500 }
}
