import SwiftUI
import Charts

nonisolated struct ProgressProjectionPoint: Identifiable {
    var id: String { "\(date.timeIntervalSince1970)" }
    let date: Date
    let kg: Double
}

/// Weigh-ins line plus a dashed projection from today toward the target (clipped to 120 days).
struct ProgressWeightChart: View {
    @Environment(\.palette) private var p
    let entries: [WeightEntry]
    let trend: GoalProjection.Trend?
    let targetKg: Double?
    let projectedDate: Date?
    let units: Units

    private var projectionPoints: [ProgressProjectionPoint] {
        guard let trend, let targetKg, let projectedDate else { return [] }
        let today = Calendar.current.startOfDay(for: .now)
        let clippedEnd = min(projectedDate, Calendar.current.date(byAdding: .day, value: 120, to: today) ?? projectedDate)
        guard clippedEnd > today else { return [] }
        let days = clippedEnd.timeIntervalSince(today) / 86_400
        let endKg = trend.currentKg + trend.slopePerDay * days
        // If clipped before the target date, stop short of the target; otherwise land on it.
        let finalKg = projectedDate <= clippedEnd ? targetKg : endKg
        return [
            ProgressProjectionPoint(date: today, kg: trend.currentKg),
            ProgressProjectionPoint(date: clippedEnd, kg: finalKg)
        ]
    }

    var body: some View {
        Chart {
            ForEach(entries) { e in
                LineMark(x: .value("Date", e.date), y: .value("Weight", UnitFormat.weightValue(e.kg, units)))
                    .foregroundStyle(p.primary.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                PointMark(x: .value("Date", e.date), y: .value("Weight", UnitFormat.weightValue(e.kg, units)))
                    .foregroundStyle(p.primary)
                    .symbolSize(30)
            }
            ForEach(projectionPoints) { pt in
                LineMark(x: .value("Date", pt.date), y: .value("Weight", UnitFormat.weightValue(pt.kg, units)), series: .value("Projection", "Projection"))
                    .foregroundStyle(p.accentText)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [6, 5]))
            }
            if let targetKg {
                RuleMark(y: .value("Target", UnitFormat.weightValue(targetKg, units)))
                    .foregroundStyle(p.success)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("Target \(UnitFormat.weight(targetKg, units))")
                            .font(.outfit(11, .semibold)).foregroundStyle(p.success)
                    }
            }
        }
        .frame(height: 190)
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine().foregroundStyle(p.divider)
                AxisValueLabel().font(.outfit(11)).foregroundStyle(p.muted)
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel().font(.outfit(11)).foregroundStyle(p.muted)
            }
        }
        .accessibilityLabel("Weight chart")
    }
}

/// Seven-day score bars (0...100); today is full strength, other days faded.
struct ProgressScoreWeekChart: View {
    @Environment(\.palette) private var p
    let week: [DailyScore]

    private func weekdayLabel(_ day: String) -> String {
        guard let d = DayKey.date(day) else { return day }
        return d.formatted(.dateTime.weekday(.abbreviated))
    }

    var body: some View {
        Chart {
            ForEach(week, id: \.day) { s in
                BarMark(x: .value("Day", weekdayLabel(s.day)), y: .value("Score", s.total))
                    .foregroundStyle(s.day == DayKey.today ? p.primary : p.primary.opacity(0.35))
                    .cornerRadius(6)
            }
        }
        .frame(height: 170)
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine().foregroundStyle(p.divider)
                AxisValueLabel().font(.outfit(11)).foregroundStyle(p.muted)
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel().font(.outfit(11)).foregroundStyle(p.muted)
            }
        }
        .accessibilityLabel("Last 7 days of scores")
    }
}
