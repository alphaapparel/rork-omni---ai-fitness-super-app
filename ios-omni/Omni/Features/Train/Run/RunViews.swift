import SwiftUI
import MapKit
import UniformTypeIdentifiers

// MARK: - Shared pieces

private func mapCoords(_ route: [RunCoord]?) -> [CLLocationCoordinate2D] {
    (route ?? []).map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
}

/// A non-interactive map of a saved route.
struct RunRouteMap: View {
    @Environment(\.palette) private var p
    let route: [RunCoord]?

    var body: some View {
        let coords = mapCoords(route)
        Group {
            if coords.count > 1 {
                Map(initialPosition: .automatic, interactionModes: []) {
                    MapPolyline(coordinates: coords).stroke(p.primary, lineWidth: 5)
                    if let f = coords.first { Marker("Start", coordinate: f).tint(p.success) }
                    if let l = coords.last { Marker("Finish", coordinate: l).tint(p.primary) }
                }
                .mapStyle(.standard(elevation: .flat))
            } else {
                ZStack {
                    p.card
                    Label("No map for this run", systemImage: "map").font(.outfit(14)).foregroundStyle(p.muted)
                }
            }
        }
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityLabel(coords.count > 1 ? "Map of your route" : "No map for this run")
    }
}

struct RunSplitsTable: View {
    @Environment(\.palette) private var p
    let splits: [RunSplit]
    let units: Units

    var body: some View {
        if !splits.isEmpty {
            FlatCard {
                VStack(spacing: 10) {
                    HStack {
                        Text(RunFormat.unit(units)).frame(maxWidth: .infinity, alignment: .leading)
                        Text("Time").frame(maxWidth: .infinity, alignment: .center)
                        Text("Pace").frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .font(.outfit(12, .medium)).foregroundStyle(p.muted).accessibilityHidden(true)
                    ForEach(splits) { s in
                        HStack {
                            Text(s.isPartial ? "\(s.index) (\(s.fraction.formatted(.number.precision(.fractionLength(2)))))" : "\(s.index)")
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(RunFormat.duration(s.seconds)).frame(maxWidth: .infinity, alignment: .center)
                            Text(RunFormat.pace(s.pace)).frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        .font(.outfit(16, .medium)).foregroundStyle(p.text).monospacedDigit()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(RunFormat.unit(units)) \(s.index): \(RunFormat.spokenDuration(s.seconds)), \(RunFormat.spokenPace(s.pace, units))")
                    }
                }
            }
        }
    }
}

private struct RunStatTriple: View {
    let meters: Double, seconds: Double, units: Units
    var body: some View {
        let pace = RunMath.pace(meters: meters, seconds: seconds, units: units)
        FlatCard {
            HStack(alignment: .top, spacing: 0) {
                StatColumn(value: RunFormat.distance(meters, units), label: RunFormat.unit(units))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Distance \(RunFormat.distance(meters, units)) \(units == .imperial ? "miles" : "kilometres")")
                StatColumn(value: RunFormat.duration(seconds), label: "time")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Time \(RunFormat.spokenDuration(seconds))")
                StatColumn(value: RunFormat.pace(pace), label: "pace /\(RunFormat.unit(units))")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Average pace \(RunFormat.spokenPace(pace, units))")
            }
        }
    }
}

/// Splits recomputed from a stored run.
private func splitsOf(_ run: RunRecord, _ units: Units) -> [RunSplit] {
    RunMath.splits(run.series ?? [], unitMeters: RunMath.unitMeters(units))
}

// MARK: - Summary / detail

struct RunSummaryView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    let run: RunRecord
    var bests: [RunBest] = []
    var onDone: (() -> Void)? = nil

    private var banner: String? {
        guard !bests.isEmpty else { return nil }
        let x = bests.map(\.title).joined(separator: ", ")
        switch store.profile.coach {
        case .hype: return "New personal best: \(x)! YOU'RE FLYING! 🎉"
        case .calm: return "A new personal best: \(x). Lovely, steady work."
        case .tough: return "New best: \(x). Earned it. Keep going."
        case .friendly: return "New personal best: \(x)! So proud of you 💜"
        }
    }

    var body: some View {
        let units = store.units
        VStack(alignment: .leading, spacing: Space.section) {
            if let banner {
                Text(banner).font(.sora(16, .bold)).foregroundStyle(p.pillSelectedText)
                    .padding(Space.card).frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.primary, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            RunRouteMap(route: run.route)
            RunStatTriple(meters: run.meters, seconds: Double(run.durationSeconds), units: units)
            RunSplitsTable(splits: splitsOf(run, units), units: units)
            FlatCard {
                HStack {
                    StatColumn(value: "\(RunMath.calories(weightKg: store.profile.weightKg, meters: run.meters))", label: "kcal (estimate)")
                    StatColumn(value: run.date.formatted(.dateTime.month(.abbreviated).day()), label: run.date.formatted(.dateTime.hour().minute()))
                }
            }
            if let onDone { PrimaryButton(title: "Done", action: onDone) }
        }
    }
}

// MARK: - Flow

struct RunFlowView: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(RunTracker.self) private var tracker
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scene

    @State private var consent = RunSettings.hasConsent
    @State private var summary: (run: RunRecord, bests: [RunBest])?
    @State private var pending: (run: RunRecord, bests: [RunBest])?
    @State private var saveFailed = false
    @State private var showLimit = false
    @State private var showManual = false
    @State private var showSettings = false
    @State private var showHistory = false
    @State private var importing = false
    @State private var importError: String?
    @State private var importPreview: RunRecord?
    @State private var tooShort = false
    @AppStorage("run.noticeSeen") private var noticeSeen = false

    private var atFreeLimit: Bool {
        !store.profile.isPremium && data.runsThisWeek.count >= RunRules.freeRunsPerWeek
    }

    var body: some View {
        ZStack {
            p.background.ignoresSafeArea()
            if let summary {
                summaryScreen(summary)
            } else if tracker.phase == .idle {
                startScreen
            } else {
                RunLiveView(onFinish: { finishRun($0) })
            }
        }
        .onAppear { tracker.units = store.units; tracker.refreshAuthorization() }
        .onChange(of: scene) { if scene == .active { tracker.refreshAuthorization() } }
        .sheet(isPresented: $showLimit) { RunLimitSheet().environment(store).environment(\.palette, p) }
        .sheet(isPresented: $showManual) {
            RunManualSheet { saved in showManual = false; present(saved) }
                .environment(store).environment(data).environment(\.palette, p)
        }
        .sheet(isPresented: $showSettings) { RunSettingsSheet().environment(store).environment(\.palette, p) }
        .sheet(isPresented: $showHistory) { RunHistoryView().environment(store).environment(data).environment(\.palette, p) }
        .sheet(item: $importPreview) { run in
            OmniSheet(title: "Check this run") {
                RunRouteMap(route: run.route)
                RunStatTriple(meters: run.meters, seconds: Double(run.durationSeconds), units: store.units)
                PrimaryButton(title: "Save run") {
                    if atFreeLimit { importPreview = nil; showLimit = true; return }
                    importPreview = nil
                    present(run)
                }
            }
            .environment(store).environment(\.palette, p)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "gpx") ?? .xml, .xml, .data]) { result in
            handleImport(result)
        }
        .alert("Couldn't import", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(importError ?? "") }
        .alert("Couldn't save", isPresented: $saveFailed) {
            Button("Try again") { if let pending { Task { await save(pending.run, bests: pending.bests) } } }
            Button("Not now", role: .cancel) { }
        } message: { Text("Your run couldn't save yet. It's kept on this device — try again in a moment.") }
        .alert("Run too short", isPresented: $tooShort) {
            Button("OK", role: .cancel) {}
        } message: { Text("That run was too short to save.") }
    }

    // MARK: Start

    private var startScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                HStack {
                    Button { Haptics.tap(); dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(p.text)
                            .frame(width: 44, height: 44).background(p.card, in: Circle())
                    }
                    .accessibilityLabel("Close")
                    Spacer()
                    Button("Your runs") { Haptics.tap(); showHistory = true }
                        .font(.outfit(16, .semibold)).foregroundStyle(p.accentText)
                }
                Text("Run").font(.sora(34, .bold)).foregroundStyle(p.text)

                if tracker.interrupted != nil { interruptedCard }
                if tracker.locationDenied { deniedCard }
                if tracker.noSignal { noSignalCard }
                if !noticeSeen {
                    FlatCard {
                        EmptyNote(icon: "iphone", text: "Keep Omni open and your screen on while you run.")
                    }
                }
                Text("When you tap Start, your phone will ask to share your location. We use it only while this screen is open to draw your route and measure distance.")
                    .font(.outfit(14)).foregroundStyle(p.muted)

                Button {
                    Haptics.tap(); consent.toggle(); RunSettings.setConsent(consent)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: consent ? "checkmark.square.fill" : "square")
                            .font(.system(size: 24)).foregroundStyle(consent ? p.primary : p.muted)
                        Text("I agree to Omni using my precise location to record my runs.")
                            .font(.outfit(15)).foregroundStyle(p.text).multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isButton)
                .accessibilityValue(consent ? "Checked" : "Not checked")
                Link("Privacy policy", destination: AppConstants.privacyURL)
                    .font(.outfit(14, .semibold)).foregroundStyle(p.accentText)

                Button(action: startTapped) {
                    Text("Start").font(.sora(26, .bold)).foregroundStyle(p.pillSelectedText)
                        .frame(width: 168, height: 168)
                        .background(consent ? p.primary : p.primary.opacity(0.35), in: Circle())
                }
                .buttonStyle(BounceStyle())
                .disabled(!consent)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Start run")
                Text("Without location consent you can still add runs by hand or import a GPX file.")
                    .font(.outfit(13)).foregroundStyle(p.muted).multilineTextAlignment(.center)

                VStack(spacing: 12) {
                    SecondaryButton(title: "Add a run by hand", icon: "square.and.pencil") { showManual = true }
                    SecondaryButton(title: "Import a GPX file", icon: "square.and.arrow.down") { importing = true }
                    SecondaryButton(title: "Run settings", icon: "gearshape") { showSettings = true }
                }
            }
            .padding(.horizontal, Space.screen).padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
    }

    private func startTapped() {
        guard consent else { return }
        if atFreeLimit { showLimit = true; return }
        noticeSeen = true
        tracker.units = store.units
        tracker.start()
    }

    private var deniedCard: some View {
        FlatCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Location is turned off for Omni").font(.sora(17, .bold)).foregroundStyle(p.text)
                Text("To record a run: open Settings → Omni → Location, choose “While Using the App”, then come back and tap Start.")
                    .font(.outfit(14)).foregroundStyle(p.muted)
                SecondaryButton(title: "Open Settings", icon: "gear") {
                    if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) }
                }
            }
        }
    }

    private var noSignalCard: some View {
        FlatCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("We can't find a GPS signal").font(.sora(17, .bold)).foregroundStyle(p.text)
                Text("Check that Location is on, step outside or near a window, and try again.")
                    .font(.outfit(14)).foregroundStyle(p.muted)
            }
        }
    }

    private var interruptedCard: some View {
        let snap = tracker.interrupted
        let units = store.units
        return FlatCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Your last run was interrupted").font(.sora(17, .bold)).foregroundStyle(p.text)
                if let snap {
                    Text("We kept \(RunFormat.distance(snap.engine.distance, units)) \(RunFormat.unit(units)) and \(RunFormat.duration(snap.moving)) on this device.")
                        .font(.outfit(14)).foregroundStyle(p.muted)
                }
                PrimaryButton(title: "Resume run") { tracker.units = store.units; tracker.resumeInterrupted() }
                SecondaryButton(title: "Save what was recorded") {
                    if let rec = tracker.saveInterrupted() { finishRun(rec, fromTracker: false) }
                    else { tracker.clearSnapshot(); tooShort = true }
                }
                Button("Discard it") { Haptics.warning(); tracker.clearSnapshot() }
                    .font(.outfit(15, .semibold)).foregroundStyle(p.warning)
            }
        }
    }

    // MARK: Finish / save

    private func finishRun(_ rec: RunRecord?, fromTracker: Bool = true) {
        guard let rec else { tooShort = true; return }
        let bests = RunMath.newBests(rec, previous: data.allRuns)
        if atFreeLimit { pending = (rec, bests); showLimit = true; return }
        Task { await save(rec, bests: bests) }
    }

    private func present(_ rec: RunRecord) {
        let bests = RunMath.newBests(rec, previous: data.allRuns)
        Task { await save(rec, bests: bests) }
    }

    private func save(_ rec: RunRecord, bests: [RunBest]) async {
        pending = (rec, bests)
        let ok = await data.saveRun(rec)
        if ok {
            tracker.clearSnapshot()
            pending = nil
            Haptics.success()
            if !bests.isEmpty { Haptics.success() }
            summary = (rec, bests)
            if RunSettings.saveToHealth { try? await RunHealth.save(rec) }
        } else {
            Haptics.warning()
            saveFailed = true
        }
    }

    private func summaryScreen(_ s: (run: RunRecord, bests: [RunBest])) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                Text("Nice run").font(.sora(32, .bold)).foregroundStyle(p.text)
                RunSummaryView(run: s.run, bests: s.bests) { summary = nil; dismiss() }
            }
            .padding(.horizontal, Space.screen).padding(.vertical, 16)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: GPX

    private func handleImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size > RunRules.maxFileBytes {
            importError = RunImportError.tooBig.errorDescription; return
        }
        guard let raw = try? Data(contentsOf: url) else { importError = RunImportError.unreadable.errorDescription; return }
        do { importPreview = try GPXImporter.parse(raw, hideEnds: RunSettings.hideEnds) }
        catch { importError = (error as? LocalizedError)?.errorDescription ?? RunImportError.unreadable.errorDescription }
    }
}

// MARK: - Live

struct RunLiveView: View {
    @Environment(OmniStore.self) private var store
    @Environment(RunTracker.self) private var tracker
    @Environment(\.palette) private var p
    let onFinish: (RunRecord?) -> Void

    @State private var hold: CGFloat = 0
    @State private var camera: MapCameraPosition = .userLocation(followsHeading: false, fallback: .automatic)

    private var title: String {
        switch tracker.phase {
        case .running: "Running"
        case .autoPaused: "Auto-paused"
        case .paused: "Paused"
        default: "Getting ready"
        }
    }

    private var gps: (label: String, tint: Color, bars: Int) {
        guard let a = tracker.accuracy else { return ("No GPS signal yet", p.muted, 0) }
        let n = Int(a.rounded())
        if a <= 10 { return ("Strong · ±\(n) m", p.success, 3) }
        if a <= 25 { return ("Good · ±\(n) m", p.success, 2) }
        if a <= 50 { return ("Weak · ±\(n) m", p.warning, 1) }
        return ("No GPS signal yet · ±\(n) m", p.warning, 0)
    }

    var body: some View {
        let units = store.units
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text(title).font(.sora(24, .bold)).foregroundStyle(p.text)
                    Spacer()
                    HStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 2).fill(i < gps.bars ? gps.tint : p.divider)
                                .frame(width: 5, height: CGFloat(8 + i * 5))
                        }
                    }
                    .frame(height: 18, alignment: .bottom)
                    Text(gps.label).font(.outfit(13, .medium)).foregroundStyle(gps.tint)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(title). GPS \(gps.label)")

                if tracker.phase == .acquiring {
                    FlatCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 10) {
                                ProgressView().tint(p.primary)
                                Text("Finding a good GPS signal…").font(.sora(17, .bold)).foregroundStyle(p.text)
                            }
                            Text("The clock starts as soon as we have a clear fix. Standing outside helps.")
                                .font(.outfit(14)).foregroundStyle(p.muted)
                            SecondaryButton(title: "Cancel") { tracker.cancelAcquiring(); }
                        }
                    }
                } else {
                    Text(RunFormat.duration(tracker.movingSeconds))
                        .font(.sora(76, .bold)).monospacedDigit().foregroundStyle(p.text)
                        .minimumScaleFactor(0.5).lineLimit(1).frame(maxWidth: .infinity)
                        .accessibilityLabel("Moving time \(RunFormat.spokenDuration(tracker.movingSeconds))")
                    FlatCard {
                        HStack(alignment: .top, spacing: 0) {
                            StatColumn(value: RunFormat.distance(tracker.distance, units), label: RunFormat.unit(units))
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("Distance \(RunFormat.distance(tracker.distance, units)) \(units == .imperial ? "miles" : "kilometres")")
                            StatColumn(value: tracker.distance >= 10 ? RunFormat.pace(tracker.currentPace) : "–", label: "current pace")
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("Current pace \(RunFormat.spokenPace(tracker.currentPace, units))")
                            StatColumn(value: RunFormat.pace(tracker.averagePace), label: "average pace")
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("Average pace \(RunFormat.spokenPace(tracker.averagePace, units))")
                        }
                    }
                    Map(position: $camera) {
                        UserAnnotation()
                        MapPolyline(coordinates: tracker.routeCoordinates).stroke(p.primary, lineWidth: 5)
                    }
                    .mapStyle(.standard(elevation: .flat))
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .accessibilityHidden(true)

                    controls
                    RunSplitsTable(splits: tracker.splits, units: units)
                }
            }
            .padding(.horizontal, Space.screen).padding(.vertical, 16)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private var controls: some View {
        VStack(spacing: 12) {
            if tracker.phase == .paused || tracker.phase == .autoPaused {
                PrimaryButton(title: "Resume", icon: "play.fill") { tracker.resume() }
            } else {
                PrimaryButton(title: "Pause", icon: "pause.fill") { tracker.pause() }
            }
            ZStack(alignment: .leading) {
                Capsule().fill(p.card)
                GeometryReader { g in
                    Capsule().fill(p.warning.opacity(0.55)).frame(width: g.size.width * hold)
                }
                Text("Hold to finish").font(.sora(16, .bold)).foregroundStyle(p.text).frame(maxWidth: .infinity)
            }
            .frame(height: 56).clipShape(Capsule())
            .onLongPressGesture(minimumDuration: 1.2, maximumDistance: 60) {
                hold = 0
                onFinish(tracker.finish())
            } onPressingChanged: { pressing in
                if pressing {
                    Haptics.tap()
                    withAnimation(.linear(duration: 1.2)) { hold = 1 }
                } else {
                    withAnimation(.easeOut(duration: 0.2)) { hold = 0 }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Hold to finish")
            .accessibilityHint("Press and hold to end the run")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onFinish(tracker.finish()) }
        }
    }
}

// MARK: - Free limit

struct RunLimitSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p

    var body: some View {
        OmniSheet(title: "Run limit") {
            FlatCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Free plans save 3 runs a week, and you've saved 3 this week.")
                        .font(.sora(18, .bold)).foregroundStyle(p.text)
                    Text("Premium saves as many runs as you like. A run you already recorded stays on this phone until you save or discard it.")
                        .font(.outfit(14)).foregroundStyle(p.muted)
                }
            }
            PrimaryButton(title: "See Premium", icon: "sparkles") {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.showPaywall = true }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Manual

struct RunManualSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p
    let onSave: (RunRecord) -> Void

    @State private var date = Date()
    @State private var distance = ""
    @State private var hours = ""
    @State private var minutes = ""
    @State private var seconds = ""
    @State private var showLimit = false

    private var meters: Double? {
        guard let v = Double(distance.replacingOccurrences(of: ",", with: ".")), v > 0 else { return nil }
        return v * RunMath.unitMeters(store.units)
    }
    private var total: Int { (Int(hours) ?? 0) * 3600 + (Int(minutes) ?? 0) * 60 + (Int(seconds) ?? 0) }
    private var error: String? {
        guard let m = meters else { return nil }
        if m < RunRules.minManualM || m > RunRules.maxManualM { return "Distance must be between 10 m and 500 km." }
        if total > RunRules.maxManualSeconds { return "Time can't be more than 48 hours." }
        return nil
    }
    private var valid: Bool { meters != nil && total > 0 && error == nil }

    var body: some View {
        OmniSheet(title: "Add a run by hand") {
            FlatCard {
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                    .font(.outfit(16)).tint(p.primary)
            }
            FlatCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Distance (\(RunFormat.unit(store.units)))").font(.outfit(13, .medium)).foregroundStyle(p.muted)
                    TextField("0.0", text: $distance).keyboardType(.decimalPad).font(.sora(24, .bold)).foregroundStyle(p.text)
                    Divider().overlay(p.divider)
                    Text("Time").font(.outfit(13, .medium)).foregroundStyle(p.muted)
                    HStack(spacing: 12) {
                        field("h", $hours); field("min", $minutes); field("sec", $seconds)
                    }
                    if let m = meters, total > 0 {
                        let pace = RunMath.pace(meters: m, seconds: Double(total), units: store.units)
                        Text("Pace: \(RunFormat.pace(pace)) /\(RunFormat.unit(store.units))")
                            .font(.outfit(15, .semibold)).foregroundStyle(p.accentText)
                    }
                    if let error { Text(error).font(.outfit(13)).foregroundStyle(p.warning) }
                }
            }
            PrimaryButton(title: "Save run", disabled: !valid) {
                guard let m = meters else { return }
                if !store.profile.isPremium && data.runsThisWeek.count >= RunRules.freeRunsPerWeek { showLimit = true; return }
                onSave(RunRecord(date: date, miles: m / RunRules.mileM, durationSeconds: total, distanceM: m, series: nil, route: nil, source: "manual"))
            }
        }
        .sheet(isPresented: $showLimit) { RunLimitSheet().environment(store).environment(\.palette, p) }
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        HStack(spacing: 6) {
            TextField("0", text: text).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                .font(.sora(20, .bold)).foregroundStyle(p.text).frame(maxWidth: .infinity)
            Text(label).font(.outfit(13)).foregroundStyle(p.muted)
        }
        .padding(12).background(p.pillTrack, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Settings

struct RunSettingsSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @AppStorage(RunSettings.autoPauseKey) private var autoPause = true
    @AppStorage(RunSettings.hideEndsKey) private var hideEnds = true
    @AppStorage(RunSettings.healthKey) private var health = false

    var body: some View {
        OmniSheet(title: "Run settings") {
            ListCard {
                row("Auto-pause", "Pause the clock when you stop moving", $autoPause)
                row("Hide the start and end of my routes", "Leaves the first and last 200 m off saved maps", $hideEnds)
                row("Save runs to Apple Health", "Adds each finished run as a workout with distance and route", Binding(
                    get: { health },
                    set: { on in
                        if on {
                            Task {
                                if await RunHealth.requestAuthorization() { health = true }
                                else { health = false; store.showToast("Apple Health access wasn't allowed. You can change it in the Health app.") }
                            }
                        } else { health = false }
                    }))
            }
        }
    }

    private func row(_ title: String, _ sub: String, _ b: Binding<Bool>) -> some View {
        Toggle(isOn: b) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.outfit(16, .medium)).foregroundStyle(p.text)
                Text(sub).font(.outfit(13)).foregroundStyle(p.muted)
            }
        }
        .tint(p.primary).padding(.vertical, 8)
    }
}

// MARK: - History

struct RunHistoryView: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p
    @State private var selected: RunRecord?

    var body: some View {
        let units = store.units
        let bests = RunMath.personalBests(data.allRuns)
        OmniSheet(title: "Your runs") {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Personal bests")
                ListCard {
                    ForEach(RunBest.allCases) { b in
                        ListRow(icon: "trophy", title: b.title, subtitle: nil) {
                            Text(bestText(b, bests[b], units)).font(.sora(15, .bold)).foregroundStyle(p.text).monospacedDigit()
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "All runs")
                if data.allRuns.isEmpty {
                    FlatCard { EmptyNote(icon: "figure.run", text: "No runs yet. Your finished runs will show up here.") }
                } else {
                    ListCard {
                        ForEach(data.allRuns) { run in
                            Button { selected = run } label: { RunRow(run: run) }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .sheet(item: $selected) { run in
            OmniSheet(title: run.date.formatted(.dateTime.month(.abbreviated).day().year())) {
                RunSummaryView(run: run)
            }
            .environment(store).environment(\.palette, p)
        }
    }

    private func bestText(_ b: RunBest, _ v: Double?, _ units: Units) -> String {
        guard let v else { return "–" }
        return b == .longest ? "\(RunFormat.distance(v, units)) \(RunFormat.unit(units))" : RunFormat.duration(v)
    }
}

struct RunRow: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    let run: RunRecord

    var body: some View {
        let units = store.units
        ListRow(
            icon: "figure.run",
            title: run.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()),
            subtitle: "\(RunFormat.duration(Double(run.durationSeconds))) · \(RunFormat.pace(RunMath.pace(meters: run.meters, seconds: Double(run.durationSeconds), units: units)))/\(RunFormat.unit(units))"
        ) {
            Text("\(RunFormat.distance(run.meters, units)) \(RunFormat.unit(units))")
                .font(.sora(15, .bold)).foregroundStyle(p.text).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}
