import SwiftUI

/// Water card used on Home and in the Log tab: glasses, amount, progress and quick adds.
struct WaterCard: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let day = DayKey.today
    private var total: Double { store.water(on: day) }
    private var goal: Double { store.profile.waterGoalMl > 0 ? store.profile.waterGoalMl : 2000 }
    private var glasses: Int { Int((total / 250).rounded(.down)) }
    private var goalGlasses: Int { max(1, Int((goal / 250).rounded())) }
    private var hasAny: Bool { store.data.water.contains { $0.day == day } }

    private var amountText: String {
        if store.units == .imperial {
            return "\(glasses * 8) fl oz of \(goalGlasses * 8) fl oz"
        }
        return "\(Int(total.rounded())) ml of \(Int(goal.rounded())) ml"
    }

    var body: some View {
        FlatCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(p.water)
                        .frame(width: 38, height: 38)
                        .background(p.water.opacity(0.14), in: .circle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Water").font(.sora(17, .semibold)).foregroundStyle(p.text)
                        Text(amountText).font(.outfit(13)).foregroundStyle(p.muted)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 8)
                    Text("\(glasses) / \(goalGlasses) glasses")
                        .font(.outfit(14, .semibold)).foregroundStyle(p.water)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(p.border.opacity(0.5))
                        Capsule().fill(p.water)
                            .frame(width: geo.size.width * (goal > 0 ? min(1, total / goal) : 0))
                            .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.85), value: total)
                    }
                }
                .frame(height: 10)
                .accessibilityElement()
                .accessibilityLabel("Water progress")
                .accessibilityValue("\(glasses) of \(goalGlasses) glasses")

                HStack(spacing: 10) {
                    addButton("Glass", ml: 250)
                    addButton("Bottle", ml: 500)
                    Button {
                        Haptics.tap()
                        store.undoWater(day: day)
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(hasAny ? p.text : p.muted.opacity(0.5))
                            .frame(width: 48, height: 48)
                            .overlay(Circle().strokeBorder(p.border, lineWidth: 1))
                            .contentShape(.circle)
                    }
                    .buttonStyle(.bounce)
                    .disabled(!hasAny)
                    .accessibilityLabel("Undo last water")
                }
            }
        }
    }

    private func addButton(_ title: String, ml: Double) -> some View {
        Button {
            Haptics.tap()
            store.addWater(ml, day: day)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 13, weight: .bold))
                Text(title).font(.outfit(15, .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(p.water, in: .capsule)
        }
        .buttonStyle(.bounce)
        .accessibilityLabel("Add a \(title.lowercased()) of water, \(Int(ml)) millilitres")
    }
}
