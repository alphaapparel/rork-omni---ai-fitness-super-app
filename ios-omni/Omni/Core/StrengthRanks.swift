import SwiftUI

enum RankTier: Int, CaseIterable, Comparable {
    case iron, bronze, silver, gold, platinum, diamond

    static func < (a: RankTier, b: RankTier) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .iron: "Iron"
        case .bronze: "Bronze"
        case .silver: "Silver"
        case .gold: "Gold"
        case .platinum: "Platinum"
        case .diamond: "Diamond"
        }
    }
    var color: Color {
        switch self {
        case .iron: RankColors.iron
        case .bronze: RankColors.bronze
        case .silver: RankColors.silver
        case .gold: RankColors.gold
        case .platinum: RankColors.platinum
        case .diamond: RankColors.diamond
        }
    }
    var next: RankTier? { RankTier(rawValue: rawValue + 1) }
}

enum RankedLift: String, CaseIterable, Identifiable {
    case bench, squat, deadlift, overheadPress, row, pullUp
    var id: String { rawValue }

    var title: String {
        switch self {
        case .bench: "Bench"
        case .squat: "Squat"
        case .deadlift: "Deadlift"
        case .overheadPress: "Overhead press"
        case .row: "Barbell row"
        case .pullUp: "Pull-ups"
        }
    }

    var usesReps: Bool { self == .pullUp }

    /// Thresholds for Bronze, Silver, Gold, Platinum, Diamond (×BW, or reps for pull-ups).
    func thresholds(_ sex: Sex) -> [Double] {
        let male = sex == .male
        switch self {
        case .bench: return male ? [0.5, 0.75, 1.0, 1.5, 2.0] : [0.25, 0.5, 0.75, 1.0, 1.5]
        case .squat: return male ? [0.75, 1.25, 1.5, 2.25, 2.75] : [0.5, 0.75, 1.25, 1.5, 2.0]
        case .deadlift: return male ? [1.0, 1.5, 2.0, 2.5, 3.0] : [0.5, 1.0, 1.25, 1.75, 2.5]
        case .overheadPress: return male ? [0.35, 0.55, 0.75, 1.0, 1.4] : [0.2, 0.35, 0.5, 0.75, 1.0]
        case .row: return male ? [0.4, 0.65, 0.9, 1.2, 1.5] : [0.25, 0.4, 0.65, 0.9, 1.2]
        case .pullUp: return male ? [1, 5, 10, 15, 20] : [1, 3, 6, 10, 15]
        }
    }

    /// Name matching: lowercase, split on non-alphanumerics, drop optional words, match the core.
    static func match(_ raw: String) -> RankedLift? {
        let tokens = raw.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let optional: Set<String> = ["barbell", "bb", "flat", "back", "high", "low", "bar", "conventional", "sumo", "standing", "strict", "bent", "over", "bentover", "pendlay", "bodyweight"]
        let core = tokens.filter { !optional.contains($0) }.joined(separator: " ")
        let hadBarbell = tokens.contains("barbell") || tokens.contains("bb")
        switch core {
        case "bench", "bench press": return .bench
        case "squat", "squats": return .squat
        case "deadlift", "deadlifts", "dead lift": return .deadlift
        case "overhead press", "ohp", "military press": return .overheadPress
        case "shoulder press": return hadBarbell ? .overheadPress : nil
        case "row", "rows":
            let rowish: Set<String> = ["barbell", "bb", "bent", "bentover", "pendlay"]
            return tokens.contains(where: { rowish.contains($0) }) ? .row : nil
        case "pull up", "pull ups", "pullup", "pullups": return .pullUp
        default: return nil
        }
    }
}

struct LiftRank: Identifiable {
    var id: RankedLift { lift }
    let lift: RankedLift
    let tier: RankTier
    /// Best est. 1RM in kg, or best reps for pull-ups.
    let best: Double
    /// 0…1 progress toward next tier.
    let progress: Double
    /// Amount still needed for next tier (kg or reps); nil at Diamond.
    let toNext: Double?
}

enum StrengthRanks {
    /// Epley estimated 1-rep max.
    static func oneRepMax(weightKg: Double, reps: Int) -> Double {
        guard reps > 0, weightKg > 0 else { return 0 }
        let r = min(reps, 12)
        return r == 1 ? weightKg : weightKg * (1 + Double(r) / 30)
    }

    /// Best values per ranked lift from completed sets.
    static func bests(_ workouts: [WorkoutLog]) -> [RankedLift: Double] {
        var out: [RankedLift: Double] = [:]
        for w in workouts {
            for ex in w.exercises {
                guard let lift = RankedLift.match(ex.name) else { continue }
                for s in ex.sets where s.done && s.reps > 0 && (lift.usesReps || s.weightKg > 0) {
                    let v = lift.usesReps ? Double(s.reps) : oneRepMax(weightKg: s.weightKg, reps: s.reps)
                    out[lift] = max(out[lift] ?? 0, v)
                }
            }
        }
        return out
    }

    static func rank(lift: RankedLift, best: Double, bodyweightKg: Double, sex: Sex) -> LiftRank {
        let th = lift.thresholds(sex)
        let value = lift.usesReps ? best : (bodyweightKg > 0 ? best / bodyweightKg : 0)
        var tierIndex = 0
        for (i, t) in th.enumerated() where value >= t { tierIndex = i + 1 }
        let tier = RankTier(rawValue: tierIndex) ?? .iron
        guard tierIndex < th.count else {
            return LiftRank(lift: lift, tier: tier, best: best, progress: 1, toNext: nil)
        }
        let lower = tierIndex == 0 ? 0 : th[tierIndex - 1]
        let upper = th[tierIndex]
        let progress = max(0, min(1, (value - lower) / max(0.0001, upper - lower)))
        let needed = lift.usesReps ? max(0, upper - best) : max(0, upper * bodyweightKg - best)
        return LiftRank(lift: lift, tier: tier, best: best, progress: progress, toNext: needed)
    }

    static func bodyweightKg(_ store: OmniStore) -> Double {
        if let w = store.data.weights.max(by: { $0.date < $1.date }), w.kg > 0 { return w.kg }
        return store.profile.weightKg
    }

    /// Rank-ups for a just-finished workout. Only lifts with an earlier best count (first time is a baseline).
    static func rankUps(before: [WorkoutLog], after: [WorkoutLog], bodyweightKg: Double, sex: Sex) -> [(lift: RankedLift, tier: RankTier)] {
        let old = bests(before), new = bests(after)
        var out: [(RankedLift, RankTier)] = []
        for lift in RankedLift.allCases {
            guard let o = old[lift], let n = new[lift] else { continue }
            let ot = rank(lift: lift, best: o, bodyweightKg: bodyweightKg, sex: sex).tier
            let nt = rank(lift: lift, best: n, bodyweightKg: bodyweightKg, sex: sex).tier
            if nt > ot { out.append((lift, nt)) }
        }
        return out
    }

    struct NewPB: Identifiable {
        var id: String { name + (heaviest ? "w" : "e") }
        let name: String
        let heaviest: Bool
        let kg: Double
    }

    /// New personal bests in `log` compared with earlier workouts. First log of an exercise is a baseline (not announced).
    static func newPBs(log: WorkoutLog, before: [WorkoutLog]) -> [NewPB] {
        func stats(_ sets: [LoggedSet]) -> (w: Double, e: Double) {
            var w = 0.0, e = 0.0
            for s in sets where s.done && s.weightKg > 0 && s.reps > 0 {
                w = max(w, s.weightKg); e = max(e, oneRepMax(weightKg: s.weightKg, reps: s.reps))
            }
            return (w, e)
        }
        var out: [NewPB] = []
        for ex in log.exercises {
            let key = ex.name.lowercased().trimmingCharacters(in: .whitespaces)
            let prior = before.flatMap(\.exercises).filter { $0.name.lowercased().trimmingCharacters(in: .whitespaces) == key }
            guard !prior.isEmpty else { continue }
            let old = prior.map { stats($0.sets) }
            let oldW = old.map(\.w).max() ?? 0, oldE = old.map(\.e).max() ?? 0
            guard oldW > 0 || oldE > 0 else { continue }
            let cur = stats(ex.sets)
            if cur.w > oldW + 0.05 { out.append(NewPB(name: ex.name, heaviest: true, kg: cur.w)) }
            if cur.e > oldE + 0.05 { out.append(NewPB(name: ex.name, heaviest: false, kg: cur.e)) }
        }
        return out
    }

    static func lifts(store: OmniStore) -> [LiftRank] {
        let bests = bests(store.data.workouts)
        return RankedLift.allCases.compactMap { lift in
            guard let b = bests[lift] else { return nil }
            return rank(lift: lift, best: b, bodyweightKg: bodyweightKg(store), sex: store.profile.sex)
        }
    }

    /// Overall rank = average tier of ranked lifts.
    static func overall(store: OmniStore) -> RankTier? {
        let l = lifts(store: store)
        guard !l.isEmpty else { return nil }
        let avg = Double(l.map(\.tier.rawValue).reduce(0, +)) / Double(l.count)
        return RankTier(rawValue: Int(avg.rounded())) ?? .iron
    }
}

/// Tier pill.
struct RankPill: View {
    let tier: RankTier
    var small = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: tier == .diamond ? "diamond.fill" : "shield.fill")
                .font(.system(size: small ? 9 : 11, weight: .bold))
            Text(tier.title).font(.outfit(small ? 11 : 13, .bold)).lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(tier == .iron || tier == .diamond || tier == .bronze ? .white : .black)
        .padding(.horizontal, small ? 8 : 10)
        .padding(.vertical, small ? 4 : 6)
        .background(tier.color, in: .capsule)
        .shadow(color: tier.color.opacity(0.5), radius: 6)
    }
}
