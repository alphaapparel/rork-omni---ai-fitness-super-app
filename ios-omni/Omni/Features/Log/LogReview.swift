import SwiftUI

// MARK: - Photo "Anything added?" chips

enum LogAddOn: String, CaseIterable, Identifiable {
    case oil, dressing, cheese, drink
    var id: String { rawValue }
    var title: String {
        switch self {
        case .oil: "Oil or butter"
        case .dressing: "Dressing or sauce"
        case .cheese: "Cheese"
        case .drink: "Drink (soda or juice)"
        }
    }
    var item: FoodItem {
        switch self {
        case .oil: FoodItem(name: "Oil or butter", serving: "1 tbsp", calories: 120, protein: 0, carbs: 0, fat: 14)
        case .dressing: FoodItem(name: "Dressing or sauce", serving: "2 tbsp", calories: 90, protein: 0, carbs: 4, fat: 8)
        case .cheese: FoodItem(name: "Cheese", serving: "1 oz (28 g)", calories: 110, protein: 7, carbs: 1, fat: 9)
        case .drink: FoodItem(name: "Drink (soda or juice)", serving: "1 can (12 fl oz)", calories: 140, protein: 0, carbs: 38, fat: 0)
        }
    }
}

// MARK: - Review ("Check before saving")

struct LogReviewView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var items: [FoodItem]
    @Binding var selectedMeal: MealType
    let source: FoodSource
    let dayKey: String
    let onBack: () -> Void
    let onAddAnother: () -> Void
    let onSaved: () -> Void

    struct Row: Identifiable {
        var id = UUID()
        var base: FoodItem
        var portion = 1.0
        var addOn: LogAddOn? = nil

        var item: FoodItem {
            guard portion != 1 else { return base }
            var s = base
            s.serving = "\(portion.formatted(.number.precision(.fractionLength(0...2))))× \(base.serving)"
            s.calories = (base.calories * portion).rounded()
            s.protein = (base.protein * portion * 10).rounded() / 10
            s.carbs = (base.carbs * portion * 10).rounded() / 10
            s.fat = (base.fat * portion * 10).rounded() / 10
            return s
        }
    }

    private enum EditTarget: Identifiable {
        case row(UUID), new
        var id: String { switch self { case .row(let i): i.uuidString; case .new: "new" } }
    }
    private enum AITarget: Identifiable {
        case row(UUID), meal
        var id: String { switch self { case .row(let i): i.uuidString; case .meal: "meal" } }
    }

    @State private var rows: [Row] = []
    @State private var loaded = false
    @State private var editing: EditTarget?
    @State private var aiTarget: AITarget?
    @State private var flashIDs: Set<UUID> = []
    @State private var totalGlow = false
    @State private var undoRows: [Row]?
    @State private var note: String?
    @State private var saveError: String?

    private var current: [FoodItem] { rows.map(\.item) }
    private var named: [FoodItem] { current.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty } }
    private var totalCal: Double { named.reduce(0) { $0 + $1.calories } }
    private var totalP: Double { named.reduce(0) { $0 + $1.protein } }
    private var totalC: Double { named.reduce(0) { $0 + $1.carbs } }
    private var totalF: Double { named.reduce(0) { $0 + $1.fat } }
    private var isAI: Bool { source == .photo || source == .text }
    private var wholeMealAI: Bool { source == .photo || source == .barcode }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    mealPills
                    if let note, !note.isEmpty {
                        Text("“\(note)”")
                            .font(.outfit(15)).italic().foregroundStyle(p.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if wholeMealAI { wholeMealBar }
                    ForEach($rows) { $row in
                        rowCard($row)
                    }
                    if source == .photo { addOnSection }
                    addAnother
                    totalsBar
                    if let saveError {
                        Text(saveError).font(.outfit(14)).foregroundStyle(p.warning)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isStaticText)
                    }
                    PrimaryButton(title: "Save to \(selectedMeal.title)", icon: "checkmark") { save() }
                    if isAI { AILabel() }
                }
                .padding(20)
                .padding(.bottom, 24)
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            rows = items.map { Row(base: $0) }
            if rows.count == 1, !rows[0].base.hasNutrition, source == .text {
                editing = .row(rows[0].id)
            }
        }
        .sheet(item: $editing) { target in
            LogReviewEditSheet(initial: initialItem(for: target), isNew: { if case .new = target { true } else { false } }()) { saved in
                applyEdit(saved, target: target)
            }
            .environment(store)
            .environment(\.palette, store.palette)
        }
        .sheet(item: $aiTarget) { target in
            LogAIEditSheet(items: aiItems(target)) { newItems, newNote in
                applyAI(newItems, note: newNote, target: target)
            }
            .environment(store)
            .environment(\.palette, store.palette)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Button { onBack() } label: {
                Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(p.text)
                    .frame(width: 40, height: 40)
                    .background(p.card, in: .circle)
            }
            .buttonStyle(.bounce)
            .accessibilityLabel("Back")
            VStack(alignment: .leading, spacing: 1) {
                Text("Check before saving").font(.sora(20, .bold)).foregroundStyle(p.text)
                Text(dayKey == DayKey.today ? "Today" : (DayKey.date(dayKey)?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? dayKey))
                    .font(.outfit(12)).foregroundStyle(p.muted)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var mealPills: some View {
        HStack(spacing: 6) {
            ForEach(MealType.allCases) { meal in
                let on = selectedMeal == meal
                Button {
                    Haptics.tap()
                    withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8)) { selectedMeal = meal }
                } label: {
                    Text(meal.title)
                        .font(.outfit(13, on ? .bold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(on ? p.pillSelectedText : p.text)
                        .frame(maxWidth: .infinity).frame(height: 38)
                        .background(on ? p.primary : p.card, in: .capsule)
                }
                .buttonStyle(.bounce)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
    }

    private var wholeMealBar: some View {
        HStack(spacing: 10) {
            Button {
                Haptics.tap()
                aiTarget = .meal
            } label: {
                Label("AI Edit whole meal", systemImage: "sparkles")
                    .font(.outfit(14, .semibold)).foregroundStyle(p.accentText)
                    .padding(.horizontal, 14).frame(height: 40)
                    .background(p.primary.opacity(0.14), in: .capsule)
            }
            .buttonStyle(.bounce)
            if let undoRows {
                Button {
                    Haptics.tap()
                    withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8)) { rows = undoRows }
                    self.undoRows = nil
                    flash(rows.map(\.id))
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                        .font(.outfit(14, .semibold)).foregroundStyle(p.text)
                        .padding(.horizontal, 14).frame(height: 40)
                        .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
                }
                .buttonStyle(.bounce)
                .accessibilityLabel("Undo AI edit")
            }
            Spacer()
        }
    }

    // MARK: Rows

    private func rowCard(_ row: Binding<Row>) -> some View {
        let r = row.wrappedValue
        let item = r.item
        let flashed = flashIDs.contains(r.id)
        let savedValues = savedBarcodeValues(for: item)
        let missingNutrition = !item.hasNutrition && item.barcode != nil
        return FlatCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name.isEmpty ? "Unnamed food" : item.name)
                            .font(.outfit(17, .semibold)).foregroundStyle(item.name.isEmpty ? p.muted : p.text)
                            .fixedSize(horizontal: false, vertical: true)
                        if !item.serving.isEmpty {
                            Text(item.serving).font(.outfit(13)).foregroundStyle(p.muted)
                        }
                    }
                    Spacer(minLength: 8)
                    Text(item.calories.cal + " cal")
                        .font(.sora(16, .bold)).foregroundStyle(p.text).monospacedDigit()
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(flashed ? p.primary.opacity(0.22) : .clear, in: .capsule)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: flashed)
                }
                HStack(spacing: 12) {
                    macro("P", item.protein, p.protein)
                    macro("C", item.carbs, p.carbs)
                    macro("F", item.fat, p.fat)
                    if r.addOn != nil {
                        Text("Estimated").font(.outfit(11, .bold)).foregroundStyle(p.accentText)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(p.primary.opacity(0.14), in: .capsule)
                    }
                }
                .font(.outfit(13))

                if source == .photo && r.addOn == nil {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("Portion").font(.outfit(13, .semibold)).foregroundStyle(p.muted)
                            Spacer()
                            Text("\(row.wrappedValue.portion.formatted(.number.precision(.fractionLength(0...2))))×")
                                .font(.outfit(13, .bold)).foregroundStyle(p.text).monospacedDigit()
                        }
                        Slider(value: row.portion, in: 0.25...3, step: 0.25) { editingNow in
                            if !editingNow { flash([r.id]) }
                        }
                        .tint(p.primary)
                        .accessibilityLabel("Portion")
                        .accessibilityValue("\(row.wrappedValue.portion.formatted(.number.precision(.fractionLength(0...2)))) times")
                        .onChange(of: row.wrappedValue.portion) { _, _ in Haptics.tap() }
                    }
                }

                if missingNutrition {
                    Button { editing = .row(r.id) } label: {
                        Label("Nutrition not found – tap to add", systemImage: "exclamationmark.triangle.fill")
                            .font(.outfit(13, .semibold)).foregroundStyle(p.warning)
                    }
                    .buttonStyle(.bounce)
                } else if calorieMismatch(item) {
                    Label("Check this against your label", systemImage: "exclamationmark.circle")
                        .font(.outfit(13, .semibold)).foregroundStyle(p.warning)
                }
                if savedValues, let code = item.barcode {
                    HStack(spacing: 8) {
                        Label("Your saved values", systemImage: "checkmark.seal.fill")
                            .font(.outfit(12, .semibold)).foregroundStyle(p.success)
                        Spacer()
                        Button("Reset to database") { resetBarcode(rowID: r.id, code: code) }
                            .font(.outfit(12, .semibold)).foregroundStyle(p.primary)
                            .buttonStyle(.bounce)
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        Haptics.tap()
                        aiTarget = .row(r.id)
                    } label: {
                        Label("AI Edit", systemImage: "sparkles")
                            .font(.outfit(13, .semibold)).foregroundStyle(p.accentText)
                            .padding(.horizontal, 12).frame(height: 36)
                            .background(p.primary.opacity(0.14), in: .capsule)
                    }
                    .buttonStyle(.bounce)
                    Spacer()
                    iconButton("pencil", label: "Edit \(item.name)") { editing = .row(r.id) }
                    iconButton("trash", label: "Delete \(item.name)") {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.85)) {
                            rows.removeAll { $0.id == r.id }
                        }
                    }
                }
            }
        }
        .transition(.scale(scale: 0.96).combined(with: .opacity))
    }

    private func macro(_ letter: String, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(letter) \(value.formatted(.number.precision(.fractionLength(0...1))))g").foregroundStyle(p.muted)
        }
    }

    private func iconButton(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: {
            Image(systemName: name).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(p.text).frame(width: 40, height: 36)
                .background(p.pillTrack, in: .capsule)
        }
        .buttonStyle(.bounce)
        .accessibilityLabel(label)
    }

    // MARK: Add-ons

    private var addOnSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Anything added?").font(.sora(16, .semibold)).foregroundStyle(p.text)
            Text("Photos often miss these. Tap to add a typical amount.")
                .font(.outfit(13)).foregroundStyle(p.muted)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(LogAddOn.allCases) { kind in
                    let on = rows.contains { $0.addOn == kind }
                    Button { toggleAddOn(kind) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.title).font(.outfit(13, .semibold)).foregroundStyle(p.text)
                                .multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.8)
                            Text(on ? "Estimated" : "\(kind.item.serving) · \(kind.item.calories.cal) cal")
                                .font(.outfit(11, on ? .bold : .regular))
                                .foregroundStyle(on ? p.accentText : p.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).frame(minHeight: 56)
                        .background(on ? p.primary.opacity(0.16) : p.card, in: .rect(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(on ? p.primary : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.bounce)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                    .accessibilityLabel("\(kind.title), \(kind.item.serving), \(kind.item.calories.cal) calories")
                }
            }
        }
    }

    private func toggleAddOn(_ kind: LogAddOn) {
        Haptics.tap()
        withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8)) {
            if let i = rows.firstIndex(where: { $0.addOn == kind }) {
                rows.remove(at: i)
            } else {
                let row = Row(base: kind.item, addOn: kind)
                rows.append(row)
                flash([row.id])
            }
        }
        if !rows.contains(where: { $0.addOn == kind }) { flash([]) }
    }

    private var addAnother: some View {
        Button {
            Haptics.tap()
            editing = .new
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 14, weight: .bold))
                Text("Add another").font(.outfit(15, .semibold))
            }
            .foregroundStyle(p.accentText)
            .frame(maxWidth: .infinity).frame(height: 52)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(p.primary.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            )
            .contentShape(.rect)
        }
        .buttonStyle(.bounce)
    }

    private var totalsBar: some View {
        FlatCard {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Total").font(.outfit(13, .medium)).foregroundStyle(p.muted)
                    Text("\(totalCal.cal) cal").font(.sora(26, .heavy)).foregroundStyle(p.text).monospacedDigit()
                        .shadow(color: totalGlow ? p.glow.opacity(0.9) : .clear, radius: totalGlow ? 12 : 0)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: totalGlow)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("P \(totalP.g) · C \(totalC.g) · F \(totalF.g)")
                        .font(.outfit(13, .medium)).foregroundStyle(p.muted)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text("\(named.count) food\(named.count == 1 ? "" : "s")")
                        .font(.outfit(12)).foregroundStyle(p.muted)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Helpers

    private func flash(_ ids: [UUID]) {
        flashIDs.formUnion(ids)
        totalGlow = true
        Task {
            try? await Task.sleep(for: .milliseconds(1600))
            flashIDs.subtract(ids)
            totalGlow = false
        }
    }

    private func calorieMismatch(_ item: FoodItem) -> Bool {
        guard item.barcode != nil, item.calories > 0, item.protein + item.carbs + item.fat > 0 else { return false }
        let est = item.protein * 4 + item.carbs * 4 + item.fat * 9
        return abs(est - item.calories) / max(item.calories, 1) > 0.3
    }

    private func savedBarcodeValues(for item: FoodItem) -> Bool {
        guard let code = item.barcode, let saved = store.data.barcodeCorrections[code] else { return false }
        return saved.calories == item.calories && saved.protein == item.protein && saved.carbs == item.carbs && saved.fat == item.fat
    }

    private func resetBarcode(rowID: UUID, code: String) {
        Task {
            store.data.barcodeCorrections[code] = nil
            if var fresh = await LogBarcodeLookup.fetch(code: code),
               let i = rows.firstIndex(where: { $0.id == rowID }) {
                fresh.barcode = code
                rows[i].base = fresh
                rows[i].portion = 1
                flash([rowID])
                Haptics.success()
            } else {
                store.showToast("Couldn't reach the food database. Your saved values were cleared.")
            }
        }
    }

    private func initialItem(for target: EditTarget) -> FoodItem {
        switch target {
        case .new: FoodItem(name: "", serving: "", calories: 0, protein: 0, carbs: 0, fat: 0)
        case .row(let id): rows.first { $0.id == id }?.item ?? FoodItem(name: "", serving: "", calories: 0, protein: 0, carbs: 0, fat: 0)
        }
    }

    private func applyEdit(_ saved: FoodItem, target: EditTarget) {
        switch target {
        case .new:
            let row = Row(base: saved)
            withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8)) { rows.append(row) }
            flash([row.id])
        case .row(let id):
            guard let i = rows.firstIndex(where: { $0.id == id }) else { return }
            rows[i].base = saved
            rows[i].portion = 1
            flash([id])
        }
        if let code = saved.barcode { store.data.barcodeCorrections[code] = saved }
    }

    private func aiItems(_ target: AITarget) -> [FoodItem] {
        switch target {
        case .meal: named
        case .row(let id): rows.first { $0.id == id }.map { [$0.item] } ?? []
        }
    }

    private func applyAI(_ new: [FoodItem], note newNote: String?, target: AITarget) {
        switch target {
        case .meal:
            undoRows = rows
            let fresh = new.map { Row(base: $0) }
            withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8)) { rows = fresh }
            flash(fresh.map(\.id))
        case .row(let id):
            guard let i = rows.firstIndex(where: { $0.id == id }) else { return }
            let fresh = new.map { Row(base: $0) }
            let barcode = rows[i].base.barcode
            var replacement = fresh
            if let barcode, !replacement.isEmpty { replacement[0].base.barcode = barcode }
            withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8)) {
                rows.replaceSubrange(i...i, with: replacement)
            }
            flash(replacement.map(\.id))
        }
        if let newNote, !newNote.isEmpty { note = newNote }
        Haptics.success()
    }

    private func save() {
        let toSave = named
        guard !toSave.isEmpty else {
            saveError = "Add at least one food."
            Haptics.warning()
            return
        }
        if let bad = toSave.first(where: { !$0.hasNutrition }) {
            saveError = "“\(bad.name)” has no calories yet. Tap the pencil to add them, or try Type it."
            Haptics.warning()
            return
        }
        saveError = nil
        store.logFoods(toSave, meal: selectedMeal, day: dayKey, source: source)
        store.showToast("Saved to \(selectedMeal.title)")
        onSaved()
    }

    /// Hands the current rows back to the flow when adding from another method.
    func syncOut() { items = current }
}

// MARK: - Edit sheet (pencil / Add another)

struct LogReviewEditSheet: View {
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    let initial: FoodItem
    let isNew: Bool
    let onSave: (FoodItem) -> Void

    @State private var name = ""
    @State private var serving = ""
    @State private var cal = ""
    @State private var pro = ""
    @State private var carb = ""
    @State private var fat = ""
    @State private var error: String?

    var body: some View {
        OmniSheet(title: isNew ? "Add food" : "Edit food") {
            field("Name", text: $name, placeholder: "e.g. Greek yogurt")
            field("Serving", text: $serving, placeholder: "e.g. 1 cup (240 g)")
            HStack(spacing: 10) {
                field("Calories", text: $cal, placeholder: "0", numeric: true)
                field("Protein g", text: $pro, placeholder: "0", numeric: true)
            }
            HStack(spacing: 10) {
                field("Carbs g", text: $carb, placeholder: "0", numeric: true)
                field("Fat g", text: $fat, placeholder: "0", numeric: true)
            }
            if let error { Text(error).font(.outfit(13)).foregroundStyle(p.warning) }
            PrimaryButton(title: "Done", icon: "checkmark") {
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { error = "Give it a name first."; return }
                var item = initial
                item.name = trimmed
                item.serving = serving
                item.calories = num(cal); item.protein = num(pro); item.carbs = num(carb); item.fat = num(fat)
                onSave(item)
                dismiss()
            }
        }
        .onAppear {
            name = initial.name; serving = initial.serving
            cal = initial.calories == 0 ? "" : initial.calories.formatted(.number.precision(.fractionLength(0...1)))
            pro = initial.protein == 0 ? "" : initial.protein.formatted(.number.precision(.fractionLength(0...1)))
            carb = initial.carbs == 0 ? "" : initial.carbs.formatted(.number.precision(.fractionLength(0...1)))
            fat = initial.fat == 0 ? "" : initial.fat.formatted(.number.precision(.fractionLength(0...1)))
        }
    }

    private func num(_ s: String) -> Double { max(0, Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0) }

    private func field(_ title: String, text: Binding<String>, placeholder: String, numeric: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.outfit(13, .semibold)).foregroundStyle(p.muted)
            TextField(placeholder, text: text)
                .keyboardType(numeric ? .decimalPad : .default)
                .font(.outfit(16)).foregroundStyle(p.text)
                .padding(.horizontal, 14).frame(height: 48)
                .background(p.card, in: .rect(cornerRadius: 16, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - AI Edit sheet

struct LogAIEditSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    let items: [FoodItem]
    let onUse: ([FoodItem], String?) -> Void

    @State private var text = ""
    @State private var loading = false
    @State private var error: String?
    @State private var preview: [FoodItem]?
    @State private var previewNote: String?

    var body: some View {
        OmniSheet(title: "AI Edit") {
            Text("Tell the AI what to fix in plain words.")
                .font(.outfit(15)).foregroundStyle(p.muted)
            FlatCard {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(items) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.outfit(15, .semibold)).foregroundStyle(p.text)
                                Text(item.serving).font(.outfit(12)).foregroundStyle(p.muted)
                            }
                            Spacer()
                            Text("\(item.calories.cal) cal").font(.sora(14, .bold)).foregroundStyle(p.text)
                        }
                    }
                }
            }
            TextField("e.g. that was 2 slices, not 1", text: $text, axis: .vertical)
                .font(.outfit(16)).foregroundStyle(p.text)
                .padding(14)
                .background(p.card, in: .rect(cornerRadius: 18, style: .continuous))
                .accessibilityLabel("What to fix")
            if let shown = preview {
                FlatCard {
                    VStack(alignment: .leading, spacing: 8) {
                        if let previewNote, !previewNote.isEmpty {
                            Text("“\(previewNote)”").font(.outfit(14)).italic().foregroundStyle(p.muted)
                        }
                        ForEach(shown) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.outfit(15, .semibold)).foregroundStyle(p.text)
                                    Text("\(item.serving) · P \(item.protein.g) C \(item.carbs.g) F \(item.fat.g)")
                                        .font(.outfit(12)).foregroundStyle(p.muted)
                                }
                                Spacer()
                                Text("\(item.calories.cal) cal").font(.sora(14, .bold)).foregroundStyle(p.text)
                            }
                        }
                    }
                }
                HStack(spacing: 10) {
                    SecondaryButton(title: "Try again") { self.preview = nil; self.previewNote = nil }
                    PrimaryButton(title: "Use this", icon: "checkmark") {
                        onUse(shown, previewNote)
                        dismiss()
                    }
                }
            } else {
                if let error { Text(error).font(.outfit(14)).foregroundStyle(p.warning).fixedSize(horizontal: false, vertical: true) }
                PrimaryButton(title: loading ? "Working it out…" : "Fix it", icon: "sparkles", isLoading: loading,
                              disabled: text.trimmingCharacters(in: .whitespaces).isEmpty || loading) { run() }
                AILabel()
            }
        }
    }

    private func run() {
        if let message = store.limitMessage(.aiEdit) {
            dismiss()
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                Haptics.warning()
                store.limitNotice = LimitNotice(message: message)
            }
            return
        }
        let instruction = text.trimmingCharacters(in: .whitespacesAndNewlines)
        loading = true
        error = nil
        store.bumpUsage("aiEdit")
        let current = LogAIParsing.encoded(items)
        Task {
            do {
                let response = try await AIClient.json(
                    LogAIItemsResponse.self,
                    system: LogAIParsing.systemPrompt + " You are editing an existing list: return the FULL updated items list, applying the user's instruction.",
                    user: "Current items: \(current). Instruction: \"\(instruction)\". Return the complete updated list."
                )
                let updated = LogAIParsing.items(from: response)
                loading = false
                if updated.isEmpty {
                    error = "The AI couldn't work that out. Try saying it another way, or edit the numbers by hand."
                } else {
                    preview = updated
                    previewNote = response.note
                    Haptics.success()
                }
            } catch {
                loading = false
                self.error = "The AI couldn't work that out. Try saying it another way, or edit the numbers by hand."
            }
        }
    }
}
