import SwiftUI
import AVFoundation
import UIKit

// MARK: - Barcode logging screen

struct LogBarcodeView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    @StateObject private var scanner = LogBarcodeManager()
    @State private var manualCode = ""
    @State private var isLookingUp = false
    @State private var lookupError: String?
    @State private var foundItem: FoodItem?
    @State private var foundCode = ""
    @State private var servings: Double = 1
    @State private var showCorrection = false
    @State private var lastSubmittedCode = ""
    @FocusState private var manualFocused: Bool

    let onItems: ([FoodItem]) -> Void
    let onBack: () -> Void

    private var scaledItem: FoodItem? {
        guard let foundItem else { return nil }
        var scaled = foundItem
        scaled.calories *= servings
        scaled.protein *= servings
        scaled.carbs *= servings
        scaled.fat *= servings
        return scaled
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if foundItem != nil {
                resultView
            } else {
                scannerView
            }
        }
        .onAppear { scanner.requestAndConfigure() }
        .onDisappear { scanner.stop() }
        .onChange(of: scanner.detectedCode) { _, code in
            guard let code, !code.isEmpty, code != lastSubmittedCode else { return }
            lastSubmittedCode = code
            Task { await lookup(code) }
        }
    }

    // MARK: Scanner

    private var scannerView: some View {
        VStack(spacing: 16) {
            HStack {
                backButton(light: true)
                Text("Scan a barcode").font(.sora(19, .bold)).foregroundStyle(.white)
                Spacer()
                if isLookingUp {
                    ProgressView().tint(.white)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            scannerFrame

            if let lookupError {
                LogFailureCard(message: lookupError, onRetry: {
                    self.lookupError = nil
                    scanner.detectedCode = nil
                    lastSubmittedCode = ""
                }) {
                    onItems([FoodItem(name: "", serving: "", calories: 0, protein: 0, carbs: 0, fat: 0)])
                }
                .padding(.horizontal, 20)
            }

            manualEntry
                .padding(.horizontal, 20)
                .padding(.bottom, 24)

            Spacer(minLength: 0)
        }
    }

    private var scannerFrame: some View {
        ZStack {
            if scanner.authStatus == .authorized && scanner.hasCamera && scanner.barcodeUnavailable {
                VStack(spacing: 12) {
                    Image(systemName: "barcode.viewfinder").font(.system(size: 36)).foregroundStyle(.white.opacity(0.7))
                    Text("Barcode scanning isn't available on this device. Try Type it instead.")
                        .font(.outfit(14, .medium)).foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 28, style: .continuous))
            } else if scanner.authStatus == .authorized && scanner.hasCamera {
                LogCameraPreview(session: scanner.session)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            } else if scanner.authStatus == .denied || scanner.authStatus == .restricted {
                VStack(spacing: 12) {
                    Image(systemName: "camera.slash.fill").font(.system(size: 36)).foregroundStyle(.white.opacity(0.7))
                    Text("Camera access is off").font(.sora(18, .bold)).foregroundStyle(.white)
                    Text("Turn on camera permission in Settings to scan — or type the barcode below.")
                        .font(.outfit(13)).foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .font(.outfit(14, .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 20).frame(height: 44)
                    .background(p.gradient, in: .capsule)
                    .buttonStyle(.bounce)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 28, style: .continuous))
            } else if scanner.authStatus == .authorized && scanner.cameraChecked && !scanner.hasCamera {
                VStack(spacing: 12) {
                    Image(systemName: "camera.slash.fill").font(.system(size: 36)).foregroundStyle(.white.opacity(0.7))
                    Text("No camera available").font(.sora(18, .bold)).foregroundStyle(.white)
                    Text("This device has no camera to scan with — type the barcode below instead.")
                        .font(.outfit(13)).foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 28, style: .continuous))
            } else if scanner.authStatus == .authorized {
                // Camera still warming up — manual entry below still works.
                VStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text("Looking for a camera…").font(.outfit(13)).foregroundStyle(.white.opacity(0.75))
                    Text("No camera here? Type the barcode below.")
                        .font(.outfit(13)).foregroundStyle(.white.opacity(0.65))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 28, style: .continuous))
            } else {
                ProgressView().tint(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 28, style: .continuous))
            }

            // Viewfinder corners
            VStack {
                HStack {
                    corner(flipX: false, flipY: false)
                    Spacer()
                    corner(flipX: true, flipY: false)
                }
                Spacer()
                HStack {
                    corner(flipX: false, flipY: true)
                    Spacer()
                    corner(flipX: true, flipY: true)
                }
            }
            .padding(18)
            .allowsHitTesting(false)
        }
        .frame(height: 280)
        .padding(.horizontal, 20)
        .overlay(alignment: .bottom) {
            if scanner.authStatus == .authorized && scanner.hasCamera && !scanner.barcodeUnavailable && !isLookingUp {
                Text("Point at the barcode on the pack")
                    .font(.outfit(13, .medium)).foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color.black.opacity(0.45), in: .capsule)
                    .offset(y: 14)
            }
        }
    }

    private func corner(flipX: Bool, flipY: Bool) -> some View {
        Image(systemName: "corner.up.left")
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(p.glow)
            .scaleEffect(x: flipX ? -1 : 1, y: flipY ? -1 : 1)
    }

    private var manualEntry: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "barcode").foregroundStyle(.white.opacity(0.7))
                    TextField("Type the barcode", text: $manualCode)
                        .keyboardType(.numberPad)
                        .font(.sora(16, .semibold))
                        .foregroundStyle(.white)
                        .submitLabel(.search)
                        .focused($manualFocused)
                        .onSubmit { submitManual() }
                }
                .padding(.horizontal, 16)
                .frame(height: 52)
                .background(Color.white.opacity(0.12), in: .capsule)
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))

                Button("Look up") { submitManual() }
                    .font(.outfit(15, .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 20).frame(height: 52)
                    .background(p.gradient, in: .capsule)
                    .buttonStyle(.bounce)
                    .disabled(manualCode.trimmingCharacters(in: .whitespaces).isEmpty || isLookingUp)
                    .opacity(manualCode.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
            }
            Text("No camera? No problem — type the numbers under the bars.")
                .font(.outfit(12)).foregroundStyle(.white.opacity(0.6))
        }
    }

    // MARK: Result

    private var resultView: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        backButton(light: false)
                        Text("Found your food").font(.sora(20, .bold)).foregroundStyle(p.text)
                        Spacer()
                        if isLookingUp { ProgressView() }
                    }

                    if let item = foundItem {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(item.name).font(.sora(19, .bold)).foregroundStyle(p.text)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(item.serving).font(.outfit(14)).foregroundStyle(p.muted)
                                LogMacroChips(item: scaledItem ?? item)
                                HStack(alignment: .firstTextBaseline, spacing: 4) {
                                    Text((scaledItem?.calories ?? item.calories).cal)
                                        .font(.sora(28, .heavy)).foregroundStyle(p.text).monospacedDigit()
                                    Text("cal").font(.outfit(14)).foregroundStyle(p.muted)
                                    if servings != 1 {
                                        Text("× \(servingsText)").font(.outfit(13, .semibold)).foregroundStyle(p.glow)
                                    }
                                }
                            }
                        }

                        GlassCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Servings").font(.outfit(15, .semibold)).foregroundStyle(p.text)
                                    Text("Per serving: \(item.calories.cal) cal").font(.outfit(12)).foregroundStyle(p.muted)
                                }
                                Spacer()
                                servingsStepper
                            }
                        }

                        if let lookupError {
                            Text(lookupError).font(.outfit(13)).foregroundStyle(p.warning)
                        }

                        PrimaryButton(title: "Continue", icon: "arrow.right") {
                            if var scaledItem {
                                scaledItem.barcode = foundCode
                                onItems([scaledItem])
                            }
                        }

                        HStack(spacing: 12) {
                            Button {
                                scanner.detectedCode = nil
                                lastSubmittedCode = ""
                                foundItem = nil
                                servings = 1
                                lookupError = nil
                            } label: {
                                Label("Scan again", systemImage: "barcode.viewfinder")
                                    .font(.outfit(14, .semibold)).foregroundStyle(p.primary)
                            }
                            .buttonStyle(.bounce)

                            Spacer()

                            Button("Wrong product? Fix it") {
                                showCorrection = true
                            }
                            .font(.outfit(14, .semibold)).foregroundStyle(p.primary)
                            .buttonStyle(.bounce)
                        }

                        Text("Food data from Open Food Facts")
                            .font(.outfit(12)).foregroundStyle(p.muted)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .padding(20)
                .padding(.bottom, 24)
            }
        }
        .sheet(isPresented: $showCorrection) {
            LogBarcodeCorrectionSheet(code: foundCode, initial: foundItem) { corrected in
                store.data.barcodeCorrections[foundCode] = corrected
                foundItem = corrected
                servings = 1
                showCorrection = false
                Haptics.success()
                store.showToast("Correction saved for this barcode")
                store.bumpUsage("barcode")
            }
            .environment(store)
            .environment(\.palette, store.palette)
        }
    }

    private var servingsStepper: some View {
        HStack(spacing: 10) {
            stepperButton(system: "minus") {
                servings = max(0.25, (servings * 4 - 1) / 4)
            }
            Text(servingsText)
                .font(.sora(17, .bold)).foregroundStyle(p.text)
                .frame(minWidth: 44)
                .monospacedDigit()
            stepperButton(system: "plus") {
                servings = min(20, (servings * 4 + 1) / 4)
            }
        }
    }

    private var servingsText: String {
        servings == servings.rounded() ? String(Int(servings)) : String(servings)
    }

    private func stepperButton(system: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(p.gradient, in: .circle)
        }
        .buttonStyle(.bounce)
    }

    private func backButton(light: Bool) -> some View {
        Button {
            if foundItem != nil {
                foundItem = nil
                scanner.detectedCode = nil
                lastSubmittedCode = ""
                lookupError = nil
            } else {
                onBack()
            }
        } label: {
            Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold))
                .foregroundStyle(light ? .white : p.text)
                .frame(width: 40, height: 40)
                .background(light ? Color.white.opacity(0.14) : p.card, in: .circle)
                .overlay(Circle().strokeBorder(light ? .clear : p.border, lineWidth: 1))
        }
        .buttonStyle(.bounce)
        .accessibilityLabel("Back")
    }

    private func submitManual() {
        let code = manualCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty, code != lastSubmittedCode else { return }
        manualFocused = false
        lastSubmittedCode = code
        Task { await lookup(code) }
    }

    private func lookup(_ code: String) async {
        isLookingUp = true
        lookupError = nil
        store.bumpUsage("barcode")
        // Your own correction always wins.
        if let corrected = store.data.barcodeCorrections[code] {
            foundCode = code
            foundItem = corrected
            servings = 1
            isLookingUp = false
            return
        }
        let item = await LogBarcodeLookup.fetch(code: code)
        isLookingUp = false
        if let item {
            foundCode = code
            foundItem = item
            servings = 1
        } else {
            lookupError = "We couldn't find food for barcode \(code). Check the numbers, or type the food in instead."
            // Allow scanning/typing the same code again after fixing a typo.
            lastSubmittedCode = ""
        }
    }
}

// MARK: - "Wrong product? Fix it" editor

struct LogBarcodeCorrectionSheet: View {
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    let code: String
    let initial: FoodItem?
    let onSave: (FoodItem) -> Void

    @State private var name = ""
    @State private var serving = ""
    @State private var calories = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        Text("Barcode \(code) — your fix will be remembered for next time.")
                            .font(.outfit(13)).foregroundStyle(p.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        editorField(title: "Name", text: $name, placeholder: "Food name")
                        editorField(title: "Serving", text: $serving, placeholder: "e.g. 1 bar (45 g)")
                        HStack(spacing: 10) {
                            editorNumber(title: "Calories", text: $calories)
                            editorNumber(title: "Protein g", text: $protein)
                        }
                        HStack(spacing: 10) {
                            editorNumber(title: "Carbs g", text: $carbs)
                            editorNumber(title: "Fat g", text: $fat)
                        }
                        PrimaryButton(title: "Save correction", icon: "checkmark") {
                            let item = FoodItem(
                                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                serving: serving.trimmingCharacters(in: .whitespacesAndNewlines),
                                calories: Double(calories.replacingOccurrences(of: ",", with: ".")) ?? 0,
                                protein: Double(protein.replacingOccurrences(of: ",", with: ".")) ?? 0,
                                carbs: Double(carbs.replacingOccurrences(of: ",", with: ".")) ?? 0,
                                fat: Double(fat.replacingOccurrences(of: ",", with: ".")) ?? 0
                            )
                            onSave(item)
                        }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        Spacer(minLength: 8)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Fix this product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                        .font(.outfit(15, .semibold)).foregroundStyle(p.primary)
                }
            }
        }
        .onAppear {
            guard let initial else { return }
            name = initial.name
            serving = initial.serving
            calories = initial.calories == 0 ? "" : initial.calories.calNumber
            protein = initial.protein == 0 ? "" : initial.protein.calNumber
            carbs = initial.carbs == 0 ? "" : initial.carbs.calNumber
            fat = initial.fat == 0 ? "" : initial.fat.calNumber
        }
    }

    private func editorField(title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.outfit(13, .semibold)).foregroundStyle(p.muted)
            TextField(placeholder, text: text)
                .font(.outfit(16)).foregroundStyle(p.text)
                .padding(.horizontal, 16).frame(height: 52)
                .background(p.card, in: .rect(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.border, lineWidth: 1))
        }
    }

    private func editorNumber(title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.outfit(13, .semibold)).foregroundStyle(p.muted)
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .font(.sora(16, .semibold)).foregroundStyle(p.text)
                .padding(.horizontal, 14).frame(height: 52)
                .background(p.card, in: .rect(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.border, lineWidth: 1))
        }
        .frame(maxWidth: .infinity)
    }
}
