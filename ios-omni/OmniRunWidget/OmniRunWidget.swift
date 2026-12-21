import ActivityKit
import WidgetKit
import SwiftUI

/// Lock-screen and Dynamic Island view of a run in progress: time, distance and pace.
struct OmniRunLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RunActivityAttributes.self) { context in
            RunLockScreenView(state: context.state)
                .padding(16)
                .activityBackgroundTint(Color(red: 0.07, green: 0.06, blue: 0.09))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RunTimeText(state: context.state).font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit()
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(RunWidgetFormat.distance(context.state)).font(.system(size: 28, weight: .bold, design: .rounded))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("\(context.state.status) · \(RunWidgetFormat.pace(context.state))")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: "figure.run").foregroundStyle(Color(red: 0.75, green: 0.52, blue: 0.99))
            } compactTrailing: {
                Text(RunWidgetFormat.distance(context.state)).font(.caption.bold()).monospacedDigit()
            } minimal: {
                Image(systemName: "figure.run")
            }
        }
    }
}

enum RunWidgetFormat {
    static func clock(_ s: Double) -> String {
        let t = max(0, Int(s)); let h = t / 3600, m = (t % 3600) / 60, sec = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
    static func distance(_ st: RunActivityAttributes.ContentState) -> String {
        let v = st.distanceMeters / (st.imperial ? 1609.344 : 1000)
        return v.formatted(.number.precision(.fractionLength(2))) + (st.imperial ? " mi" : " km")
    }
    static func pace(_ st: RunActivityAttributes.ContentState) -> String {
        guard let p = st.paceSecondsPerUnit, st.distanceMeters >= 10 else { return "– /\(st.imperial ? "mi" : "km")" }
        let t = Int(p.rounded())
        return String(format: "%d:%02d /%@", t / 60, t % 60, st.imperial ? "mi" : "km")
    }
}

/// Counts up by itself while running; shows a frozen time when paused.
struct RunTimeText: View {
    let state: RunActivityAttributes.ContentState
    var body: some View {
        if state.isRunning {
            Text(Date(timeIntervalSinceNow: -state.movingSeconds), style: .timer)
        } else {
            Text(RunWidgetFormat.clock(state.movingSeconds))
        }
    }
}

struct RunLockScreenView: View {
    let state: RunActivityAttributes.ContentState
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(state.status.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Color(red: 0.75, green: 0.52, blue: 0.99))
                RunTimeText(state: state)
                    .font(.system(size: 38, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(RunWidgetFormat.distance(state)).font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text(RunWidgetFormat.pace(state)).font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
        }
        .accessibilityElement(children: .combine)
    }
}
