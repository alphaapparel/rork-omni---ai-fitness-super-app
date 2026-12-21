import Foundation
import CoreLocation
import HealthKit

/// Run settings, kept in UserDefaults (the views use the same keys through @AppStorage).
enum RunSettings {
    static let autoPauseKey = "run.autoPause"
    static let hideEndsKey = "run.hideEnds"
    static let healthKey = "run.saveToHealth"
    static let consentKey = "run.consentVersion"

    static var autoPause: Bool { UserDefaults.standard.object(forKey: autoPauseKey) as? Bool ?? true }
    static var hideEnds: Bool { UserDefaults.standard.object(forKey: hideEndsKey) as? Bool ?? true }
    static var saveToHealth: Bool { UserDefaults.standard.bool(forKey: healthKey) }
    static var hasConsent: Bool { UserDefaults.standard.string(forKey: consentKey) == RunRules.consentVersion }
    static func setConsent(_ on: Bool) {
        if on { UserDefaults.standard.set(RunRules.consentVersion, forKey: consentKey) }
        else { UserDefaults.standard.removeObject(forKey: consentKey) }
    }
}

/// Runs recorded on this phone, with their routes.
enum RunLibrary {
    private static var url: URL { URL.documentsDirectory.appending(path: "omni-runs.json") }

    static func load() -> [RunRecord] {
        guard let raw = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([RunRecord].self, from: raw)) ?? []
    }

    static func save(_ runs: [RunRecord]) -> Bool {
        guard let raw = try? JSONEncoder().encode(runs) else { return false }
        do { try raw.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]); return true }
        catch { return false }
    }

    static func wipe() { try? FileManager.default.removeItem(at: url) }
}

/// Writes finished runs to Apple Health as a running workout with distance and route.
enum RunHealth {
    private static var shareTypes: Set<HKSampleType> {
        [HKObjectType.workoutType(), HKSeriesType.workoutRoute(), HKQuantityType(.distanceWalkingRunning)]
    }

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Asks for permission to write workouts. Only called when the user turns the toggle on.
    static func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        let store = HKHealthStore()
        do { try await store.requestAuthorization(toShare: shareTypes, read: []) } catch { return false }
        return store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
    }

    static func save(_ run: RunRecord) async throws {
        let store = HKHealthStore()
        guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = .running
        config.locationType = .outdoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        let start = run.date
        let end = start.addingTimeInterval(max(Double(run.durationSeconds), run.route?.last?.t ?? 0, 1))
        try await builder.beginCollection(at: start)
        let distance = HKQuantitySample(type: HKQuantityType(.distanceWalkingRunning),
                                        quantity: HKQuantity(unit: .meter(), doubleValue: run.meters), start: start, end: end)
        try await builder.addSamples([distance])
        try await builder.endCollection(at: end)
        guard let workout = try await builder.finishWorkout() else { return }
        if let route = run.route, route.count > 1 {
            let routeBuilder = HKWorkoutRouteBuilder(healthStore: store, device: .local())
            let locations = route.map {
                CLLocation(coordinate: CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon), altitude: 0,
                           horizontalAccuracy: 10, verticalAccuracy: -1, timestamp: start.addingTimeInterval($0.t))
            }
            try await routeBuilder.insertRouteData(locations)
            try await routeBuilder.finishRoute(with: workout, metadata: nil)
        }
    }
}
