import SwiftUI
import Speech
import AVFoundation
import UIKit

// MARK: - Speech dictation manager

@MainActor
final class LogDictationManager: ObservableObject {
    @Published var transcript = ""
    @Published var isListening = false
    @Published var unavailableReason: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: Locale.current.identifier))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    var isAvailable: Bool { recognizer?.isAvailable ?? false }

    func toggle() {
        if isListening { stop() } else { start() }
    }

    func start() {
        guard let recognizer, recognizer.isAvailable else {
            unavailableReason = "Dictation isn't available on this device right now."
            return
        }
        Task {
            let speechStatus: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
            }
            guard speechStatus == .authorized else {
                unavailableReason = "Speech recognition permission is off. You can turn it on in Settings → Omni → Speech Recognition, or just type below."
                return
            }
            let micStatus = await AVCaptureDevice.requestAccess(for: .audio)
            guard micStatus else {
                unavailableReason = "Microphone permission is off. You can turn it on in Settings → Omni → Microphone, or just type below."
                return
            }
            unavailableReason = nil
            beginSession(recognizer: recognizer)
        }
    }

    private func beginSession(recognizer: SFSpeechRecognizer) {
        stop(restoreTranscript: true)

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            unavailableReason = "We couldn't start the microphone. Please type below instead."
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        // Keep dictation running across pauses for a natural hands-free feel.
        request.taskHint = .dictation
        recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }
        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            unavailableReason = "We couldn't start dictation. Please type below instead."
            inputNode.removeTap(onBus: 0)
            return
        }

        let baseTranscript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let result {
                    let spoken = result.bestTranscription.formattedString
                    let combined = baseTranscript.isEmpty ? spoken : "\(baseTranscript) \(spoken)"
                    self.transcript = combined
                    if result.isFinal {
                        self.stop(restoreTranscript: true)
                    }
                }
                if error != nil {
                    self.stop(restoreTranscript: true)
                }
            }
        }
        isListening = true
        Haptics.tap()
    }

    func stop(restoreTranscript: Bool = false) {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        if isListening { Haptics.tap() }
        isListening = false
    }
}

// MARK: - Type it screen

struct LogTypeView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    @State private var text = ""
    @State private var isAnalyzing = false
    @State private var errorText: String?
    @StateObject private var dictation = LogDictationManager()
    @FocusState private var focused: Bool

    let onItems: ([FoodItem]) -> Void
    let onBack: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Button { onBack() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold))
                            .foregroundStyle(p.text)
                            .frame(width: 40, height: 40)
                            .background(p.card, in: .circle)
                            .overlay(Circle().strokeBorder(p.border, lineWidth: 1))
                    }
                    .buttonStyle(.bounce)
                    .accessibilityLabel("Back to methods")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Type what you ate").font(.sora(21, .bold)).foregroundStyle(p.text)
                        Text("Describe your meal in your own words.").font(.outfit(13)).foregroundStyle(p.muted)
                    }
                }

                textBox

                if let reason = dictation.unavailableReason {
                    Text(reason)
                        .font(.outfit(13)).foregroundStyle(p.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }

                examples

                if let errorText {
                    errorCard(errorText)
                }

                PrimaryButton(title: isAnalyzing ? "Reading your meal…" : "Analyze my food", icon: "sparkles", isLoading: isAnalyzing) {
                    analyze()
                }
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isAnalyzing)
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .onDisappear { dictation.stop() }
        .onChange(of: dictation.transcript) { _, new in
            if !new.isEmpty { text = new }
        }
    }

    private var textBox: some View {
        ZStack(alignment: .bottomTrailing) {
            TextEditor(text: $text)
                .font(.outfit(17))
                .foregroundStyle(p.text)
                .scrollContentBackground(.hidden)
                .padding(14)
                .frame(minHeight: 170)
                .background(p.card, in: .rect(cornerRadius: 26, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(p.border, lineWidth: 1))
                .focused($focused)
                .accessibilityLabel("Describe your food")
            if text.isEmpty {
                Text("2 eggs, toast with butter and a coffee")
                    .font(.outfit(17))
                    .foregroundStyle(p.muted.opacity(0.7))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(18)
                    .allowsHitTesting(false)
            }
            Button {
                dictation.toggle()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: dictation.isListening ? "stop.fill" : "mic.fill")
                        .font(.system(size: 15, weight: .bold))
                    Text(dictation.isListening ? "Stop" : "Dictate")
                        .font(.outfit(14, .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(height: 42)
                .background(dictation.isListening ? AnyShapeStyle(p.warning) : AnyShapeStyle(p.gradient), in: .capsule)
                .shadow(color: (dictation.isListening ? p.warning : p.glow).opacity(0.6), radius: 12, y: 4)
            }
            .buttonStyle(.bounce)
            .padding(14)
            .accessibilityLabel(dictation.isListening ? "Stop dictation" : "Start dictation")
        }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Try something like").font(.outfit(13, .semibold)).foregroundStyle(p.muted)
            ForEach(["Grilled chicken salad with olive oil", "Oatmeal with banana and peanut butter", "2 slices of pepperoni pizza and a cola"], id: \.self) { example in
                Button { text = example; focused = true } label: {
                    Text(example)
                        .font(.outfit(14, .medium))
                        .foregroundStyle(p.text)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 44)
                        .background(p.card, in: .capsule)
                        .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
                }
                .buttonStyle(.bounce)
            }
        }
    }

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.warning)
            Text(message).font(.outfit(14)).foregroundStyle(p.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Retry") { analyze() }
                .font(.outfit(14, .semibold)).foregroundStyle(p.primary).buttonStyle(.bounce)
        }
        .padding(14)
        .background(p.card, in: .rect(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(p.border, lineWidth: 1))
    }

    private func analyze() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        dictation.stop()
        isAnalyzing = true
        errorText = nil
        store.bumpUsage("text")
        Task {
            do {
                let response = try await AIClient.json(
                    LogAIItemsResponse.self,
                    system: LogAIParsing.systemPrompt,
                    user: "Parse this description of a meal into individual food items with estimated portions: \"\(trimmed)\". \(store.aiUserContext)"
                )
                let items = LogAIParsing.items(from: response)
                isAnalyzing = false
                if items.isEmpty {
                    errorText = "We couldn't find food in that description. Try adding details like portions."
                } else {
                    onItems(items)
                }
            } catch {
                isAnalyzing = false
                errorText = "We couldn't read that meal. Check your connection and try again."
            }
        }
    }
}

// MARK: - Saved library screen

struct LogSavedView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    @State private var segment = 0 // 0 foods, 1 meals
    @State private var search = ""
    @State private var renamingMeal: SavedMeal?
    @State private var renameText = ""

    let onItems: ([FoodItem]) -> Void
    let onBack: () -> Void

    private var filteredFoods: [SavedFood] {
        let foods = store.data.savedFoods
        guard !search.isEmpty else { return foods }
        return foods.filter { $0.item.name.localizedCaseInsensitiveContains(search) }
    }

    private var filteredMeals: [SavedMeal] {
        let meals = store.data.savedMeals
        guard !search.isEmpty else { return meals }
        return meals.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Button { onBack() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold))
                        .foregroundStyle(p.text)
                        .frame(width: 40, height: 40)
                        .background(p.card, in: .circle)
                        .overlay(Circle().strokeBorder(p.border, lineWidth: 1))
                }
                .buttonStyle(.bounce)
                .accessibilityLabel("Back to methods")
                Text("Saved foods").font(.sora(21, .bold)).foregroundStyle(p.text)
                Spacer()
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(p.muted)
                TextField("Search saved…", text: $search)
                    .font(.outfit(15)).foregroundStyle(p.text)
                    .submitLabel(.search)
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(p.muted)
                    }
                    .buttonStyle(.bounce)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(p.card, in: .capsule)
            .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))

            Picker("Library", selection: $segment) {
                Text("Foods").tag(0)
                Text("Meals").tag(1)
            }
            .pickerStyle(.segmented)

            if segment == 0 {
                foodsList
            } else {
                mealsList
            }
        }
        .padding(20)
        .padding(.bottom, 20)
        .alert("Rename meal", isPresented: Binding(
            get: { renamingMeal != nil },
            set: { if !$0 { renamingMeal = nil } }
        )) {
            TextField("Meal name", text: $renameText)
            Button("Cancel", role: .cancel) { renamingMeal = nil }
            Button("Save name") { commitRename() }
        }
    }

    @ViewBuilder private var foodsList: some View {
        if store.data.savedFoods.isEmpty {
            emptyState(icon: "bookmark", title: "No saved foods yet",
                       message: "Star a food while reviewing a log and it'll live here for one-tap logging.")
        } else if filteredFoods.isEmpty {
            emptyState(icon: "magnifyingglass", title: "No matches",
                       message: "Nothing saved matches “\(search)”.")
        } else {
            List {
                ForEach(filteredFoods) { saved in
                    HStack(spacing: 10) {
                        Button {
                            Haptics.success()
                            var item = saved.item
                            item.id = UUID()
                            onItems([item])
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(saved.item.name).font(.outfit(16, .semibold)).foregroundStyle(p.text).lineLimit(1)
                                    Text(saved.item.serving).font(.outfit(12)).foregroundStyle(p.muted).lineLimit(1)
                                }
                                Spacer()
                                Text("\(saved.item.calories.cal) cal")
                                    .font(.sora(15, .bold)).foregroundStyle(p.text)
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 20)).foregroundStyle(p.primary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Log \(saved.item.name)")

                        Button {
                            toggleFavourite(saved)
                        } label: {
                            Image(systemName: saved.favourite ? "star.fill" : "star")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(saved.favourite ? RankColors.gold : p.muted)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.bounce)
                        .accessibilityLabel(saved.favourite ? "Remove \(saved.item.name) from favourites" : "Favourite \(saved.item.name)")
                    }
                    .listRowBackground(p.card)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            store.data.savedFoods.removeAll { $0.id == saved.id }
                            Haptics.tap()
                        } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder private var mealsList: some View {
        if store.data.savedMeals.isEmpty {
            emptyState(icon: "fork.knife", title: "No saved meals yet",
                       message: "In the Log tab, tap “Save as meal” on any meal group to keep it here.")
        } else if filteredMeals.isEmpty {
            emptyState(icon: "magnifyingglass", title: "No matches",
                       message: "No saved meal matches “\(search)”.")
        } else {
            List {
                ForEach(filteredMeals) { meal in
                    HStack(spacing: 10) {
                        Button {
                            Haptics.success()
                            onItems(meal.items.map { var i = $0; i.id = UUID(); return i })
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(meal.name).font(.outfit(16, .semibold)).foregroundStyle(p.text).lineLimit(1)
                                Text("\(meal.items.count) item\(meal.items.count == 1 ? "" : "s") · \(meal.calories.cal) cal")
                                    .font(.outfit(12)).foregroundStyle(p.muted)
                            }
                            Spacer()
                            Image(systemName: "plus.circle.fill").font(.system(size: 20)).foregroundStyle(p.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Log meal \(meal.name)")

                        Button {
                            renameText = meal.name
                            renamingMeal = meal
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(p.muted)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.bounce)
                        .accessibilityLabel("Rename \(meal.name)")
                    }
                    .listRowBackground(p.card)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            store.data.savedMeals.removeAll { $0.id == meal.id }
                            Haptics.tap()
                        } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    private func emptyState(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 36)).foregroundStyle(p.muted)
            Text(title).font(.sora(18, .bold)).foregroundStyle(p.text)
            Text(message).font(.outfit(14)).foregroundStyle(p.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 36)
        .padding(.horizontal, 24)
    }

    private func toggleFavourite(_ saved: SavedFood) {
        if let i = store.data.savedFoods.firstIndex(where: { $0.id == saved.id }) {
            store.data.savedFoods[i].favourite.toggle()
            Haptics.tap()
        }
    }

    private func commitRename() {
        guard let meal = renamingMeal else { return }
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty, let i = store.data.savedMeals.firstIndex(where: { $0.id == meal.id }) {
            store.data.savedMeals[i].name = name
            Haptics.success()
        }
        renamingMeal = nil
    }
}
