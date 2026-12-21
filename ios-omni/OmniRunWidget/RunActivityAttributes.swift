import ActivityKit
import Foundation

/// Shared by the app and the OmniRunWidget extension (keep the two copies identical).
nonisolated struct RunActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var status: String
        var isRunning: Bool
        var movingSeconds: Double
        var distanceMeters: Double
        var paceSecondsPerUnit: Double?
        var imperial: Bool
    }
    var name = "Run"
}
