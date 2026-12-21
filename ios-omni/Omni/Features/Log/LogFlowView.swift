import SwiftUI
import UIKit

// MARK: - Log flow orchestrator

struct LogFlowView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    let request: LogRequest

    private enum Stage: Equatable {
        case method, photo, barcode, text, saved, review
    }

    @State private var stage: Stage = .method
    @State private var items: [FoodItem] = []
    @State private var source: FoodSource = .text
    @State private var selectedMeal: MealType
    @State private var started = false

    init(request: LogRequest) {
        self.request = request
        _selectedMeal = State(initialValue: request.meal)
    }

    var body: some View {
        NavigationStack {
        ZStack {
            // Camera stages own their dark background; everything else sits on the aurora.
            if stage == .photo || stage == .barcode {
                Color.black.ignoresSafeArea()
            } else {
                AuroraBackground()
            }

            content
        }
        .onAppear {
            guard !started else { return }
            started = true
            if !request.items.isEmpty {
                items = request.items
                source = request.source
                stage = .review
            } else if let method = request.method {
                stage = stageFor(method)
                source = sourceFor(method)
            }
        }
        .sheet(item: Binding(get: { store.limitNotice }, set: { store.limitNotice = $0 })) { notice in
            LimitSheet(notice: notice)
                .environment(store)
                .environment(\.palette, store.palette)
        }
        .toolbar(stage == .photo || stage == .barcode || stage == .review ? .hidden : .automatic, for: .navigationBar)
        }
    }

    @ViewBuilder private var content: some View {
        switch stage {
        case .method:
            methodPicker
        case .photo:
            LogPhotoView(
                onItems: { found in
                    source = .photo
                    items.append(contentsOf: found)
                    stage = .review
                },
                onBack: { leave() }
            )
        case .barcode:
            LogBarcodeView(
                onItems: { found in
                    source = .barcode
                    items.append(contentsOf: found)
                    stage = .review
                },
                onBack: { leave() }
            )
        case .text:
            LogTypeView(
                onItems: { found in
                    source = .text
                    items.append(contentsOf: found)
                    stage = .review
                },
                onBack: { leave() }
            )
        case .saved:
            LogSavedView(
                onItems: { found in
                    source = .saved
                    items.append(contentsOf: found)
                    stage = .review
                },
                onBack: { leave() }
            )
        case .review:
            LogReviewView(
                items: $items,
                selectedMeal: $selectedMeal,
                source: source,
                dayKey: request.day,
                onBack: { leaveReview() },
                onAddAnother: { stage = .method },
                onSaved: {
                    Haptics.success()
                    dismiss()
                }
            )
        }
    }

    /// Back from a capture screen: return to where the person came from (the Log tab), not the method picker.
    private func leave() {
        if !items.isEmpty {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { stage = .review }
        } else if request.method != nil {
            dismiss()
        } else {
            backToMethods()
        }
    }

    private func leaveReview() {
        if request.method == nil && request.items.isEmpty { backToMethods(keepItems: false) } else { dismiss() }
    }

    private func backToMethods(keepItems: Bool = true) {
        if !keepItems { items = [] }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { stage = .method }
    }

    private func stageFor(_ method: LogMethod) -> Stage {
        switch method {
        case .photo: return .photo
        case .barcode: return .barcode
        case .text: return .text
        case .saved: return .saved
        }
    }

    private func sourceFor(_ method: LogMethod) -> FoodSource {
        switch method {
        case .photo: return .photo
        case .barcode: return .barcode
        case .text: return .text
        case .saved: return .saved
        }
    }

    // MARK: Method picker

    private var dayLabel: String {
        if request.day == DayKey.today { return "today" }
        guard let date = DayKey.date(request.day) else { return "that day" }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()).lowercased()
    }

    private var methodPicker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Log food").font(.sora(29, .heavy)).foregroundStyle(p.text)
                        Text("For \(selectedMeal.title.lowercased()) · \(dayLabel)")
                            .font(.outfit(14)).foregroundStyle(p.muted)
                    }
                    Spacer()
                }

                // Meal chips let the user correct the guess before choosing a method.
                mealChips

                VStack(spacing: 12) {
                    methodCard(.photo, "Photo", "Snap your plate — AI estimates foods and portions.", "camera.fill")
                    methodCard(.barcode, "Barcode", "Scan the pack, or type the numbers.", "barcode.viewfinder")
                    methodCard(.text, "Type it", "Describe it in your own words — or dictate it.", "text.cursor")
                    methodCard(.saved, "Saved", "Your favourites and saved meals, one tap.", "bookmark.fill")
                }

                Text("Keyboard shortcut: say it, snap it, scan it — review everything before it saves.")
                    .font(.outfit(12)).foregroundStyle(p.muted)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Cancel") { dismiss() }
                    .font(.outfit(15, .semibold)).foregroundStyle(p.primary)
            }
        }
    }

    private var mealChips: some View {
        HStack(spacing: 6) {
                ForEach(MealType.allCases) { meal in
                    mealChipButton(meal)
                }
            }
    }


    private func mealChipButton(_ meal: MealType) -> some View {
        let selected = selectedMeal == meal
        return Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selectedMeal = meal }
        } label: {
            Text("\(meal.emoji) \(meal.title)")
                .font(.outfit(13, selected ? .bold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(selected ? .white : p.text)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(selected ? AnyShapeStyle(p.gradient) : AnyShapeStyle(p.card), in: .capsule)
                .overlay(Capsule().strokeBorder(selected ? Color.clear : p.border, lineWidth: 1))
        }
        .buttonStyle(.bounce)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func methodCard(_ method: LogMethod, _ title: String, _ subtitle: String, _ icon: String) -> some View {
        Button {
            source = sourceFor(method)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { stage = stageFor(method) }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(p.gradient, in: .circle)
                    .shadow(color: p.glow.opacity(p.glowOpacity), radius: 12, y: 5)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.sora(18, .bold)).foregroundStyle(p.text)
                    Text(subtitle).font(.outfit(13)).foregroundStyle(p.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(p.muted)
            }
            .padding(16)
            .background(p.card, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(p.border, lineWidth: 1))
        }
        .buttonStyle(.bounce)
        .accessibilityLabel("Log with \(title.lowercased())")
    }
}

