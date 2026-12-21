import SwiftUI

/// Per-part bars with the reason for each score. Shared by the score sheet and Progress › Score.
struct ScoreBreakdownCard: View {
    @Environment(\.palette) private var p
    let score: DailyScore

    var body: some View {
        ListCard {
            ForEach(score.parts) { part in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(part.title).font(.outfit(16, .semibold)).foregroundStyle(p.text)
                        Spacer()
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(part.points)").font(.sora(16, .bold)).foregroundStyle(p.text).monospacedDigit()
                            Text("/ \(part.maxPoints)").font(.outfit(13, .medium)).foregroundStyle(p.muted)
                        }
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(p.text.opacity(0.07))
                            Capsule().fill(part.points == part.maxPoints ? p.success : p.primary)
                                .frame(width: geo.size.width * CGFloat(part.points) / CGFloat(max(1, part.maxPoints)))
                        }
                    }
                    .frame(height: 6)
                    Text(part.reason).font(.outfit(13)).foregroundStyle(p.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
        }
    }
}

/// Opened from the Home "Score" pill.
struct ScoreSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p

    var body: some View {
        let input = data.scoreInput(day: DayKey.today, store: store)
        let score = ScoreEngine.score(input)
        let actions = ScoreEngine.actions(input)
        OmniSheet(title: "Today's score") {
            VStack(spacing: 6) {
                Text("\(score.total)")
                    .font(.sora(72, .bold))
                    .tracking(-2)
                    .foregroundStyle(p.text)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(ScoreCopy.label(score.total)).font(.outfit(15, .medium)).foregroundStyle(p.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)

            ScoreBreakdownCard(score: score)

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: score.total >= 90 ? "You're at 90+" : "Get to 90 today")
                if actions.isEmpty {
                    FlatCard {
                        EmptyNote(icon: "checkmark.seal.fill", text: "Great day. Keep it up tomorrow.")
                    }
                } else {
                    ListCard {
                        ForEach(actions) { a in
                            ListRow(icon: "arrow.up.right", title: a.title) {
                                Text("+\(a.points)")
                                    .font(.sora(15, .bold))
                                    .foregroundStyle(p.success)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }

            Text("Your score is worked out from what you log: nutrition 30, exercise 20, sleep 20, recovery 15 and habits 15.")
                .font(.outfit(12)).foregroundStyle(p.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .presentationDetents([.large])
    }
}

enum ScoreCopy {
    static func label(_ total: Int) -> String {
        switch total {
        case 90...: "Excellent day"
        case 75..<90: "Strong day"
        case 50..<75: "Getting there"
        default: "Plenty of room today"
        }
    }
}
