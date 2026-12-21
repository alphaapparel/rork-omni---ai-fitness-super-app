import SwiftUI
import AVFoundation
import PhotosUI
import UIKit

// MARK: - Camera manager (photo capture)

@MainActor
final class LogCameraManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published var authStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published var hasCamera = false
    @Published var capturedImage: UIImage?
    @Published var flashOn = false

    let session = AVCaptureSession()
    let photoOutput = AVCapturePhotoOutput()
    private var configured = false

    func requestAndConfigure() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            Task {
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                authStatus = AVCaptureDevice.authorizationStatus(for: .video)
                if granted { configure() }
            }
        default:
            authStatus = AVCaptureDevice.authorizationStatus(for: .video)
        }
    }

    private func configure() {
        guard !configured else { return }
        configured = true
        let session = self.session
        let photoOutput = self.photoOutput
        Task.detached(priority: .userInitiated) { [session, photoOutput] in
            session.beginConfiguration()
            session.sessionPreset = .photo

            // Include .external so the cloud simulator's injected webcam is found.
            let backTypes: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external]
            var discovery = AVCaptureDevice.DiscoverySession(
                deviceTypes: backTypes, mediaType: .video, position: .back)
            var device = discovery.devices.first
            if device == nil {
                discovery = AVCaptureDevice.DiscoverySession(
                    deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera, .external],
                    mediaType: .video, position: .unspecified)
                device = discovery.devices.first
            }

            let hasCam: Bool
            if let device,
               let input = try? AVCaptureDeviceInput(device: device),
               session.canAddInput(input), session.canAddOutput(photoOutput) {
                session.addInput(input)
                session.addOutput(photoOutput)
                hasCam = true
            } else {
                hasCam = false
            }
            session.commitConfiguration()
            await MainActor.run { [weak self] in self?.hasCamera = hasCam }
            if hasCam { session.startRunning() }
        }
    }

    func capturePhoto() {
        guard hasCamera else { return }
        let settings = AVCapturePhotoSettings()
        settings.flashMode = flashOn ? .on : .off
        photoOutput.capturePhoto(with: settings, delegate: self)
        Haptics.tap()
    }

    func toggleFlash() {
        flashOn.toggle()
        Haptics.tap()
    }

    func stop() { session.stopRunning() }

    // Delegate callbacks arrive off the main actor; hop back before touching state.
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.capturedImage = image }
        }
    }
}

struct LogCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        context.coordinator.previewLayer = layer
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async {
            context.coordinator.previewLayer?.frame = uiView.bounds
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var previewLayer: AVCaptureVideoPreviewLayer?
    }
}

// MARK: - Photo logging screen

struct LogPhotoView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @StateObject private var camera = LogCameraManager()
    @State private var libraryItem: PhotosPickerItem?
    @State private var analyzingImage: UIImage?
    @State private var isAnalyzing = false
    @State private var errorText: String?
    @State private var scanPhase = false

    let onItems: ([FoodItem]) -> Void
    let onBack: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let analyzingImage {
                analyzingView(analyzingImage)
            } else {
                cameraUI
            }
        }
        .onAppear { camera.requestAndConfigure() }
        .onDisappear { camera.stop() }
        .onChange(of: camera.capturedImage) { _, image in
            if let image { beginAnalysis(image) }
        }
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    beginAnalysis(image)
                }
            }
        }
    }

    @ViewBuilder private var cameraUI: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 20)
                .padding(.top, 14)

            ZStack {
                if camera.authStatus == .authorized && camera.hasCamera {
                    LogCameraPreview(session: camera.session)
                        .ignoresSafeArea(edges: .bottom)
                } else if camera.authStatus == .denied || camera.authStatus == .restricted {
                    deniedState
                } else if camera.authStatus == .authorized && !camera.hasCamera {
                    noCameraState
                } else {
                    ProgressView().tint(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)

            bottomControls
                .padding(.bottom, 26)
        }
    }

    private var topBar: some View {
        HStack {
            Button { onBack() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.14), in: .circle)
            }
            .buttonStyle(.bounce)
            .accessibilityLabel("Back")
            Spacer()
            Text("Snap your meal").font(.sora(17, .bold)).foregroundStyle(.white)
            Spacer()
            Button { camera.toggleFlash() } label: {
                Image(systemName: camera.flashOn ? "bolt.fill" : "bolt.slash.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(camera.flashOn ? .yellow : .white)
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.14), in: .circle)
            }
            .buttonStyle(.bounce)
            .accessibilityLabel("Toggle flash")
        }
    }

    @ViewBuilder private var bottomControls: some View {
        VStack(spacing: 16) {
            if let errorText {
                Text(errorText)
                    .font(.outfit(14, .medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            HStack(spacing: 28) {
                PhotosPicker(selection: $libraryItem, matching: .images) {
                    VStack(spacing: 5) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 50, height: 50)
                            .background(Color.white.opacity(0.14), in: .circle)
                        Text("Library").font(.outfit(12, .medium)).foregroundStyle(.white.opacity(0.8))
                    }
                }
                .buttonStyle(.bounce)
                .accessibilityLabel("Choose a photo from your library")

                Button {
                    camera.capturePhoto()
                } label: {
                    ZStack {
                        Circle().fill(.white).frame(width: 76, height: 76)
                        Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 3).frame(width: 88, height: 88)
                    }
                }
                .buttonStyle(.bounce)
                .disabled(!(camera.authStatus == .authorized && camera.hasCamera))
                .opacity(camera.authStatus == .authorized && camera.hasCamera ? 1 : 0.35)
                .accessibilityLabel("Take photo")

                Button {
                    onBack()
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "text.cursor")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 50, height: 50)
                            .background(Color.white.opacity(0.14), in: .circle)
                        Text("Type it").font(.outfit(12, .medium)).foregroundStyle(.white.opacity(0.8))
                    }
                }
                .buttonStyle(.bounce)
                .accessibilityLabel("Type your food instead")
            }
            Text("Point at your plate — we'll estimate the portions.")
                .font(.outfit(13)).foregroundStyle(.white.opacity(0.65))
        }
    }

    private var deniedState: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.slash.fill").font(.system(size: 44)).foregroundStyle(.white.opacity(0.7))
            Text("Camera access is off").font(.sora(20, .bold)).foregroundStyle(.white)
            Text("Omni needs camera permission to snap your meal. You can turn it on in Settings, or pick a photo from your library below.")
                .font(.outfit(14)).foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.outfit(15, .semibold)).foregroundStyle(.white)
            .padding(.horizontal, 22).frame(height: 46)
            .background(p.gradient, in: .capsule)
            .buttonStyle(.bounce)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var noCameraState: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill").font(.system(size: 44)).foregroundStyle(.white.opacity(0.7))
            Text("No camera available").font(.sora(20, .bold)).foregroundStyle(.white)
            Text("This device has no camera Omni can use. You can still log a photo from your library, or type your food instead.")
                .font(.outfit(14)).foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Analyzing overlay

    private func analyzingView(_ image: UIImage) -> some View {
        ZStack {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
            Color.black.opacity(0.25).ignoresSafeArea()

            GeometryReader { geo in
                VStack(spacing: 0) {
                    Spacer().frame(height: geo.size.height * (scanPhase ? 0.72 : 0.18))
                    Rectangle()
                        .fill(LinearGradient(colors: [.clear, p.glow, .clear], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 4)
                        .shadow(color: p.glow, radius: 12)
                    Spacer()
                }
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { scanPhase.toggle() }
                }
            }
            .ignoresSafeArea()

            analysisStatusPanel(image)
        }
    }

    @ViewBuilder
    private func analysisStatusPanel(_ image: UIImage) -> some View {
        VStack(spacing: 10) {
            if isAnalyzing {
                analyzingLabel
            } else if let message = errorText {
                analysisErrorContent(message: message, image: image)
            }
        }
        .padding(24)
        .background(Color.black.opacity(0.45), in: .rect(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 24)
    }

    @ViewBuilder
    private var analyzingLabel: some View {
        ProgressView().tint(.white).scaleEffect(1.2)
        Text("Analyzing your meal…").font(.sora(18, .bold)).foregroundStyle(.white)
        Text("Estimating foods and portions").font(.outfit(13)).foregroundStyle(.white.opacity(0.8))
    }

    @ViewBuilder
    private func analysisErrorContent(message: String, image: UIImage) -> some View {
        LogFailureCard(message: message, onRetry: { beginAnalysis(image) }) {
            onItems([FoodItem(name: "", serving: "", calories: 0, protein: 0, carbs: 0, fat: 0)])
        }
    }

    private func retakeAfterError() {
        analyzingImage = nil
        errorText = nil
        scanPhase = false
    }

    private func beginAnalysis(_ image: UIImage) {
        analyzingImage = image
        errorText = nil
        isAnalyzing = true
        store.bumpUsage("photo")
        store.data.usage.photoScansLifetime += 1
        Task {
            guard let jpeg = AIClient.jpegForUpload(image) else {
                isAnalyzing = false
                errorText = "That photo couldn't be prepared. Try a smaller one."
                return
            }
            do {
                let response = try await AIClient.json(
                    LogAIItemsResponse.self,
                    system: LogAIParsing.systemPrompt,
                    user: "Identify every food and drink in this photo with estimated portions. \(store.aiUserContext)",
                    imageJPEG: jpeg
                )
                let items = LogAIParsing.items(from: response)
                isAnalyzing = false
                if items.isEmpty {
                    errorText = "We couldn't spot any food in that photo. Try a clearer one, or type it instead."
                } else {
                    onItems(items)
                }
            } catch {
                isAnalyzing = false
                errorText = "The photo analysis failed. Check your connection and try again."
            }
        }
    }
}

// MARK: - Barcode manager

@MainActor
final class LogBarcodeManager: NSObject, ObservableObject, AVCaptureMetadataOutputObjectsDelegate {
    @Published var authStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published var hasCamera = false
    @Published var cameraChecked = false
    /// True when the camera works but the device offers none of the barcode types we read.
    @Published var barcodeUnavailable = false
    @Published var detectedCode: String?

    let session = AVCaptureSession()
    private let metadataOutput = AVCaptureMetadataOutput()
    private var configured = false

    func requestAndConfigure() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            Task {
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                authStatus = AVCaptureDevice.authorizationStatus(for: .video)
                if granted { configure() }
            }
        default:
            break
        }
    }

    private func configure() {
        guard !configured else { return }
        configured = true
        let session = self.session
        let metadataOutput = self.metadataOutput
        Task.detached(priority: .userInitiated) { [session, metadataOutput] in
            session.beginConfiguration()
            session.sessionPreset = .high
            let discovery = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInWideAngleCamera, .external, .builtInUltraWideCamera],
                mediaType: .video, position: .unspecified)
            let hasCam: Bool
            if let device = discovery.devices.first,
               let input = try? AVCaptureDeviceInput(device: device),
               session.canAddInput(input), session.canAddOutput(metadataOutput) {
                session.addInput(input)
                session.addOutput(metadataOutput)
                metadataOutput.setMetadataObjectsDelegate(nil, queue: .main)
                hasCam = true
            } else {
                hasCam = false
            }
            session.commitConfiguration()
            // Only ask for types the output reports as available once it is connected;
            // requesting an unsupported type (e.g. org.gs1.EAN-13) raises an exception.
            let wanted: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128, .qr]
            let supported = hasCam ? wanted.filter { metadataOutput.availableMetadataObjectTypes.contains($0) } : []
            if !supported.isEmpty { metadataOutput.metadataObjectTypes = supported }
            let noBarcode = hasCam && supported.isEmpty
            await MainActor.run { [weak self] in
                self?.hasCamera = hasCam
                self?.barcodeUnavailable = noBarcode
                self?.cameraChecked = true
                if !noBarcode { self?.metadataOutput.setMetadataObjectsDelegate(self, queue: .main) }
            }
            if hasCam && !noBarcode { session.startRunning() }
        }
    }

    func stop() { session.stopRunning() }

    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let object = objects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue, !value.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.detectedCode == nil else { return }
                Haptics.success()
                self.detectedCode = value
            }
        }
    }
}

// MARK: - Barcode lookup models

nonisolated struct LogOFFResponse: Decodable {
    struct Product: Decodable {
        var product_name: String?
        var brands: String?
        var serving_size: String?
        struct Nutriments: Decodable {
            var energyKcalServing: Double?
            var energyKcal100g: Double?
            var proteinsServing: Double?
            var proteins100g: Double?
            var carbohydratesServing: Double?
            var carbohydrates100g: Double?
            var fatServing: Double?
            var fat100g: Double?

            enum CodingKeys: String, CodingKey {
                case energyKcalServing = "energy-kcal_serving"
                case energyKcal100g = "energy-kcal_100g"
                case proteinsServing = "proteins_serving"
                case proteins100g = "proteins_100g"
                case carbohydratesServing = "carbohydrates_serving"
                case carbohydrates100g = "carbohydrates_100g"
                case fatServing = "fat_serving"
                case fat100g = "fat_100g"
            }
        }
        var nutriments: Nutriments?
    }
    var status: Int?
    var product: Product?
}

nonisolated struct LogUSDAResponse: Decodable {
    struct Food: Decodable {
        struct Nutrient: Decodable {
            var nutrientId: Int?
            var value: Double?
        }
        var description: String?
        var servingSize: Double?
        var servingSizeUnit: String?
        var foodNutrients: [Nutrient]?
    }
    var foods: [Food]?
}

enum LogBarcodeLookup {
    static func fetch(code: String) async -> FoodItem? {
        // Open Food Facts first.
        if let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json"),
           let (data, response) = try? await URLSession.shared.data(from: url),
           (response as? HTTPURLResponse)?.statusCode == 200,
           let decoded = try? JSONDecoder().decode(LogOFFResponse.self, from: data),
           let product = decoded.product,
           let nutriments = product.nutriments {
            let serving = product.serving_size ?? "1 serving"
            let name = ([product.product_name, product.brands].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
                .joined(separator: " · ")
            let finalName = name.isEmpty ? "Product \(code)" : name
            return FoodItem(
                name: finalName,
                serving: serving,
                calories: nutriments.energyKcalServing ?? nutriments.energyKcal100g ?? 0,
                protein: nutriments.proteinsServing ?? nutriments.proteins100g ?? 0,
                carbs: nutriments.carbohydratesServing ?? nutriments.carbohydrates100g ?? 0,
                fat: nutriments.fatServing ?? nutriments.fat100g ?? 0
            )
        }
        // USDA fallback (per-100g nutrients scaled by serving size if known).
        var components = URLComponents(string: "https://api.nal.usda.gov/fdc/v1/foods/search")
        components?.queryItems = [
            URLQueryItem(name: "query", value: code),
            URLQueryItem(name: "api_key", value: "DEMO_KEY"),
            URLQueryItem(name: "pageSize", value: "1"),
        ]
        guard let url = components?.url,
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let decoded = try? JSONDecoder().decode(LogUSDAResponse.self, from: data),
              let food = decoded.foods?.first else { return nil }

        func value(_ id: Int) -> Double {
            food.foodNutrients?.first { $0.nutrientId == id }?.value ?? 0
        }
        let scale: Double
        if let size = food.servingSize, size > 0 {
            scale = size / 100
        } else {
            scale = 1
        }
        let servingText: String
        if let size = food.servingSize, size > 0 {
            servingText = "1 serving (\(Int(size.rounded())) \(food.servingSizeUnit ?? "g"))"
        } else {
            servingText = "1 serving (100 g)"
        }
        return FoodItem(
            name: (food.description ?? "Product \(code)").isEmpty ? "Product \(code)" : (food.description ?? "Product \(code)"),
            serving: servingText,
            calories: value(1008) * scale,
            protein: value(1003) * scale,
            carbs: value(1005) * scale,
            fat: value(1004) * scale
        )
    }
}
