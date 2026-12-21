import SwiftUI

// MARK: - Macro chips for a food row

struct LogMacroChips: View {
    @Environment(\.palette) private var p
    let item: FoodItem

    var body: some View {
        HStack(spacing: 6) {
            chip("P \(item.protein.g)", p.protein)
            chip("C \(item.carbs.g)", p.carbs)
            chip("F \(item.fat.g)", p.fat)
        }
    }

    private func chip(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.outfit(11, .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.14), in: .capsule)
    }
}

// MARK: - Single food row (used inside List sections)

struct LogFoodRow: View {
    @Environment(\.palette) private var p
    let entry: FoodEntry

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.item.name)
                    .font(.outfit(16, .semibold))
                    .foregroundStyle(p.text)
                    .lineLimit(1)
                if !entry.item.serving.isEmpty {
                    Text(entry.item.serving)
                        .font(.outfit(12))
                        .foregroundStyle(p.muted)
                        .lineLimit(1)
                }
                LogMacroChips(item: entry.item)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                HStack(spacing: 2) {
                    Text(entry.item.calories.cal)
                        .font(.sora(17, .bold))
                        .foregroundStyle(p.text)
                        .monospacedDigit()
                    Text("cal").font(.outfit(12)).foregroundStyle(p.muted)
                }
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(p.card)
    }
}

// MARK: - Item editor sheet (edit one logged FoodEntry)

struct LogItemEditorSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    let entry: FoodEntry
    @State private var name: String
    @State private var serving: String
    @State private var calories: String
    @State private var protein: String
    @State private var carbs: String
    @State private var fat: String

    init(entry: FoodEntry) {
        self.entry = entry
        _name = State(initialValue: entry.item.name)
        _serving = State(initialValue: entry.item.serving)
        _calories = State(initialValue: entry.item.calories == 0 ? "" : entry.item.calories.calNumber)
        _protein = State(initialValue: entry.item.protein == 0 ? "" : entry.item.protein.calNumber)
        _carbs = State(initialValue: entry.item.carbs == 0 ? "" : entry.item.carbs.calNumber)
        _fat = State(initialValue: entry.item.fat == 0 ? "" : entry.item.fat.calNumber)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        field(title: "Name", text: $name, placeholder: "Food name")
                        field(title: "Serving", text: $serving, placeholder: "e.g. 1 cup (240 g)")
                        HStack(spacing: 10) {
                            numberField(title: "Calories", text: $calories, placeholder: "0")
                            numberField(title: "Protein g", text: $protein, placeholder: "0")
                        }
                        HStack(spacing: 10) {
                            numberField(title: "Carbs g", text: $carbs, placeholder: "0")
                            numberField(title: "Fat g", text: $fat, placeholder: "0")
                        }
                        PrimaryButton(title: "Save changes", icon: "checkmark") { save() }
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        Spacer(minLength: 8)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Edit food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                        .font(.outfit(15, .semibold)).foregroundStyle(p.primary)
                }
            }
        }
    }

    private func save() {
        var updated = entry
        updated.item.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.item.serving = serving.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.item.calories = Double(calories.replacingOccurrences(of: ",", with: ".")) ?? 0
        updated.item.protein = Double(protein.replacingOccurrences(of: ",", with: ".")) ?? 0
        updated.item.carbs = Double(carbs.replacingOccurrences(of: ",", with: ".")) ?? 0
        updated.item.fat = Double(fat.replacingOccurrences(of: ",", with: ".")) ?? 0
        store.updateFood(updated)
        Haptics.success()
        store.showToast("Food updated")
        dismiss()
    }

    private func field(title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.outfit(13, .semibold)).foregroundStyle(p.muted)
            TextField(placeholder, text: text)
                .font(.outfit(16))
                .foregroundStyle(p.text)
                .padding(.horizontal, 16)
                .frame(height: 52)
                .background(p.card, in: .rect(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.border, lineWidth: 1))
                .submitLabel(.done)
        }
    }

    private func numberField(title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.outfit(13, .semibold)).foregroundStyle(p.muted)
            TextField(placeholder, text: text)
                .keyboardType(.decimalPad)
                .font(.sora(16, .semibold))
                .foregroundStyle(p.text)
                .padding(.horizontal, 14)
                .frame(height: 52)
                .background(p.card, in: .rect(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.border, lineWidth: 1))
        }
        .frame(maxWidth: .infinity)
    }
}

extension Double {
    /// Plain number string for editor fields ("320", "12.5") without grouping.
    var calNumber: String {
        self == self.rounded() ? String(Int(self)) : String(self)
    }
}

// MARK: - AI food-items payload shared by photo / text / AI-edit

struct LogAIItem: Decodable {
    var name: String?
    var serving: String?
    var calories: Double?
    var protein: Double?
    var carbs: Double?
    var fat: Double?
}

struct LogAIItemsResponse: Decodable {
    var items: [LogAIItem]?
    var note: String?
}

enum LogAIParsing {
    static func items(from response: LogAIItemsResponse) -> [FoodItem] {
        (response.items ?? []).compactMap { raw -> FoodItem? in
            let name = (raw.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            return FoodItem(
                name: name,
                serving: (raw.serving ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                calories: max(0, raw.calories ?? 0),
                protein: max(0, raw.protein ?? 0),
                carbs: max(0, raw.carbs ?? 0),
                fat: max(0, raw.fat ?? 0)
            )
        }
    }

    static let systemPrompt = """
    You are a nutrition assistant. Estimate the food in the input with typical portions. \
    Respond with JSON only: {"items":[{"name":"string","serving":"string like 1 cup (240 g)","calories":number,"protein":number grams,"carbs":number grams,"fat":number grams}],"note":"one short friendly coach sentence about the meal"}. \
    Use numbers without units. If nutrition is unknown use 0 — never guess wildly.
    """

    static func encoded(_ items: [FoodItem]) -> String {
        let rows = items.map { item -> [String: Any] in
            [
                "name": item.name,
                "serving": item.serving,
                "calories": item.calories,
                "protein": item.protein,
                "carbs": item.carbs,
                "fat": item.fat,
            ]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: ["items": rows]),
              let text = String(data: data, encoding: .utf8) else { return "{\"items\":[]}" }
        return text
    }
}
