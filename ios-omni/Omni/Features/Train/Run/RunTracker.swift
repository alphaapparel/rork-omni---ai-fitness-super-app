import Foundation
import CoreLocation
import ActivityKit
import Observation

nonisolated struct ActiveRunSnapshot: Codable, Sendable {
    var engine: RunEngine
    var moving: Double
    var startedAt: Date
    var savedAt: Date
}

/// Records a run: GPS fixes in, clock/distance/pace out. The rules live in `RunEngine`.
@MainActor @Observable
final class RunTracker: NSObject, CLLocationManagerDelegate {
    enum Phase { case idle, acquiring, running, autoPaused, paused }

    private(set) var phase: Phase = .idle
    private(set) var engine = RunEngine()
    private(set) var movingSeconds: Double = 0
    private(set) var accuracy: Double?
    private(set) var authStatus: CLAuthorizationStatus
    private(set) var noSignal = false
    /// A previous run that was cut off, waiting for Resume / Save / Discard.
    private(set) var interrupted: ActiveRunSnapshot?
    var units: Units = .metric

    var isActive: Bool { phase != .idle }
    var distance: Double { engine.distance }
    var locationDenied: Bool { authStatus == .denied || authStatus == .restricted }

    var splits: [RunSplit] { RunMath.splits(engine.samples, unitMeters: RunMath.unitMeters(units)) }
    var currentPace: Double? { engine.currentPace(movingNow: movingSeconds, units: units) }
    var averagePace: Double? { RunMath.pace(meters: distance, seconds: movingSeconds, units: units) }
    var routeCoordinates: [CLLocationCoordinate2D] { engine.points.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) } }

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var accum: Double = 0
    @ObservationIgnored private var since: Date?
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private var acquireStart = Date()
    @ObservationIgnored private var segmentStart: Double = 0
    @ObservationIgnored private var wantsStart = false
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastPersist = Date.distantPast
    @ObservationIgnored private var lastActivity = Date.distantPast
    @ObservationIgnored private var activity: Activity<RunActivityAttributes>?

    private static var snapshotURL: URL { URL.documentsDirectory.appending(path: "omni-active-run.json") }

    override init() {
        authStatus = CLLocationManager().authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = false
        loadInterrupted()
    }

    // MARK: Clock

    private func startClock() { if since == nil { since = Date() } }
    private func stopClock() {
        if let s = since { accum += Date().timeIntervalSince(s); since = nil }
        movingSeconds = accum
    }
    private func moving(at date: Date = Date()) -> Double {
        accum + (since.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }

    // MARK: Start / stop

    func start() {
        guard phase == .idle else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            wantsStart = true
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            authStatus = manager.authorizationStatus
        default:
            begin()
        }
    }

    func refreshAuthorization() { authStatus = manager.authorizationStatus }

    private func begin() {
        engine = RunEngine()
        accum = 0; since = nil; movingSeconds = 0
        accuracy = nil; noSignal = false
        acquireStart = Date()
        phase = .acquiring
        startUpdates()
    }

    private func startUpdates() {
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func stopUpdates() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        timer?.invalidate(); timer = nil
    }

    /// Cancel while still looking for a signal (nothing was recorded).
    func cancelAcquiring() {
        guard phase == .acquiring else { return }
        stopUpdates()
        phase = .idle
        noSignal = false
        accuracy = nil
    }

    func pause() {
        guard phase == .running || phase == .autoPaused else { return }
        stopClock()
        engine.beginNewSegment()
        phase = .paused
        Haptics.medium()
        persist(force: true); pushActivity(force: true)
    }

    func resume() {
        guard phase == .paused || phase == .autoPaused else { return }
        engine.beginNewSegment()
        segmentStart = Date().timeIntervalSince1970
        startClock()
        phase = .running
        Haptics.medium()
        pushActivity(force: true)
    }

    /// Ends the run. Returns the record, or nil when it was too short to save.
    func finish() -> RunRecord? {
        guard phase != .idle else { return nil }
        stopClock()
        stopUpdates()
        phase = .idle
        Haptics.success()
        endActivity()
        let record = engine.record(date: startedAt, moving: accum, hideEnds: RunSettings.hideEnds, source: "gps")
        if record == nil {
            Self.deleteSnapshot()
            interrupted = nil
        } else {
            persist(force: true)   // keep the run on the phone until it is saved
            loadInterrupted()
        }
        return record
    }

    // MARK: Interrupted runs

    private func loadInterrupted() {
        guard let raw = try? Data(contentsOf: Self.snapshotURL),
              let snap = try? JSONDecoder().decode(ActiveRunSnapshot.self, from: raw),
              snap.engine.distance > 0 else { interrupted = nil; return }
        interrupted = snap
    }

    /// Called once a run is safely saved (or discarded).
    func clearSnapshot() { Self.deleteSnapshot(); interrupted = nil }
    private static func deleteSnapshot() { try? FileManager.default.removeItem(at: snapshotURL) }

    func resumeInterrupted() {
        guard let snap = interrupted, phase == .idle else { return }
        engine = snap.engine
        engine.beginNewSegment()
        accum = snap.moving; since = nil; movingSeconds = snap.moving
        startedAt = snap.startedAt
        noSignal = false
        phase = .paused
        interrupted = nil
        startUpdates()
        startActivity()
    }

    func saveInterrupted() -> RunRecord? {
        guard let snap = interrupted else { return nil }
        return snap.engine.record(date: snap.startedAt, moving: snap.moving, hideEnds: RunSettings.hideEnds, source: "gps")
    }

    private func persist(force: Bool = false) {
        guard phase != .idle || force, !engine.isEmpty else { return }
        if !force && Date().timeIntervalSince(lastPersist) < 5 { return }
        lastPersist = Date()
        let snap = ActiveRunSnapshot(engine: engine, moving: moving(), startedAt: startedAt, savedAt: Date())
        if let raw = try? JSONEncoder().encode(snap) {
            try? raw.write(to: Self.snapshotURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    // MARK: Ticking

    private func tick() {
        if phase == .running { movingSeconds = moving() }
        if phase == .acquiring, !noSignal, Date().timeIntervalSince(acquireStart) > 45 { noSignal = true }
        if phase == .running, RunSettings.autoPause,
           Date().timeIntervalSince1970 - segmentStart >= RunRules.autoPauseSeconds,
           let moved = engine.movedRecently(now: Date().timeIntervalSince1970, seconds: RunRules.autoPauseSeconds),
           moved < RunRules.autoPauseMeters {
            stopClock()
            phase = .autoPaused
            Haptics.tap()
            pushActivity(force: true)
        }
        if phase != .idle && phase != .acquiring { persist() }
        pushActivity()
    }

    // MARK: Fixes

    private func handle(_ loc: CLLocation) {
        let acc = loc.horizontalAccuracy
        accuracy = acc >= 0 ? acc : nil
        guard acc >= 0 else { return }
        let t = loc.timestamp.timeIntervalSince1970
        let lat = loc.coordinate.latitude, lon = loc.coordinate.longitude
        switch phase {
        case .idle, .paused:
            break
        case .acquiring:
            guard acc <= RunRules.startAccuracy else { break }
            startedAt = Date()
            startClock()
            engine.ingest(lat: lat, lon: lon, accuracy: acc, time: t, moving: 0)
            segmentStart = t
            noSignal = false
            phase = .running
            Haptics.medium()
            startActivity()
        case .running:
            let before = engine.distance
            let outcome = engine.ingest(lat: lat, lon: lon, accuracy: acc, time: t, moving: moving())
            if outcome == .accepted {
                let unit = RunMath.unitMeters(units)
                if Int(engine.distance / unit) > Int(before / unit) { Haptics.success() }
            }
        case .autoPaused:
            guard acc <= 20, let last = engine.last,
                  RunMath.haversine(last.lat, last.lon, lat, lon) >= RunRules.autoPauseMeters else { break }
            engine.beginNewSegment()
            segmentStart = t
            startClock()
            engine.ingest(lat: lat, lon: lon, accuracy: acc, time: t, moving: moving())
            phase = .running
            Haptics.tap()
            pushActivity(force: true)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor [weak self] in for l in locations { self?.handle(l) } }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, self.phase == .acquiring else { return }
            if (error as? CLError)?.code == .denied { self.refreshAuthorization() }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authStatus = manager.authorizationStatus
            if self.wantsStart, manager.authorizationStatus != .notDetermined {
                self.wantsStart = false
                if !self.locationDenied { self.begin() }
            }
        }
    }

    // MARK: Live Activity

    private var activityState: RunActivityAttributes.ContentState {
        let title: String
        switch phase {
        case .running: title = "Running"
        case .autoPaused: title = "Auto-paused"
        case .paused: title = "Paused"
        default: title = "Getting ready"
        }
        return .init(status: title, isRunning: phase == .running, movingSeconds: moving(),
                     distanceMeters: distance, paceSecondsPerUnit: currentPace ?? averagePace, imperial: units == .imperial)
    }

    private func startActivity() {
        guard activity == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        activity = try? Activity.request(attributes: RunActivityAttributes(),
                                         content: .init(state: activityState, staleDate: nil), pushType: nil)
    }

    private func pushActivity(force: Bool = false) {
        guard let activity, phase != .idle, phase != .acquiring else { return }
        if !force && Date().timeIntervalSince(lastActivity) < 3 { return }
        lastActivity = Date()
        let content = ActivityContent(state: activityState, staleDate: nil)
        Task { await activity.update(content) }
    }

    private func endActivity() {
        guard let a = activity else { return }
        activity = nil
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }
}
