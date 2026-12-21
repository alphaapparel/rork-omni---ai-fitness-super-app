import Foundation

// MARK: - Rules (copied from the Omni web app — change them together)

nonisolated enum RunRules {
    static let mileM = 1609.344
    static let earthRadius = 6371008.8
    /// Fixes less accurate than this are ignored.
    static let maxAccuracy = 30.0
    /// The clock starts once a fix is at least this accurate.
    static let startAccuracy = 25.0
    /// A step faster than this (m/s) is a GPS jump and is dropped.
    static let maxSpeed = 10.0
    /// Steps shorter than this (m) are jitter.
    static let minStep = 2.0
    static let autoPauseMeters = 6.0
    static let autoPauseSeconds = 12.0
    static let currentPaceWindow = 30.0
    static let trimMeters = 200.0
    /// Runs shorter than this are not saved.
    static let minSaveMeters = 10.0
    static let maxPaceSeconds = 3600.0
    static let maxFileBytes = 10 * 1024 * 1024
    static let maxGPXPoints = 50_000
    static let minManualM = 10.0
    static let maxManualM = 500_000.0
    static let maxManualSeconds = 48 * 3600
    static let freeRunsPerWeek = 3
    static let consentVersion = "2026-11"
}

// MARK: - Stored shapes

/// Cumulative distance (m) and moving time (s) at one moment of a run.
nonisolated struct RunSample: Codable, Sendable, Hashable {
    var d: Double
    var m: Double
}

/// One point of the saved map route. `t` is wall-clock seconds since the run started.
nonisolated struct RunCoord: Codable, Sendable, Hashable {
    var lat: Double
    var lon: Double
    var t: Double
}

nonisolated struct RunSplit: Sendable, Hashable, Identifiable {
    var index: Int
    /// 1 for a full km/mi, less for the unfinished last one.
    var fraction: Double
    var seconds: Double
    var id: Int { index }
    var isPartial: Bool { fraction < 0.999 }
    var pace: Double? { RunMath.pace(meters: fraction, seconds: seconds, perUnit: 1) }
}

nonisolated enum RunBest: String, CaseIterable, Sendable, Identifiable {
    case oneKm, oneMile, fiveK, tenK, longest
    var id: String { rawValue }
    var title: String {
        switch self {
        case .oneKm: "Fastest 1 km"
        case .oneMile: "Fastest 1 mile"
        case .fiveK: "Fastest 5K"
        case .tenK: "Fastest 10K"
        case .longest: "Longest run"
        }
    }
    var meters: Double? {
        switch self {
        case .oneKm: 1000
        case .oneMile: RunRules.mileM
        case .fiveK: 5000
        case .tenK: 10_000
        case .longest: nil
        }
    }
}

// MARK: - Maths

nonisolated enum RunMath {
    static func haversine(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = Double.pi / 180
        let dLat = (lat2 - lat1) * r, dLon = (lon2 - lon1) * r
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * r) * cos(lat2 * r) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * RunRules.earthRadius * asin(min(1, sqrt(a)))
    }

    static func unitMeters(_ units: Units) -> Double { units == .imperial ? RunRules.mileM : 1000 }

    /// Seconds per unit, nil ("–") under 10 m or slower than 3600 s.
    /// `meters` is in `perUnit`-sized units when `perUnit` is 1 (used by splits); otherwise real metres.
    static func pace(meters: Double, seconds: Double, perUnit: Double) -> Double? {
        let units = perUnit == 1 ? meters : meters / perUnit
        guard seconds > 0, units > 0 else { return nil }
        let p = seconds / units
        return p > RunRules.maxPaceSeconds ? nil : p
    }

    static func pace(meters: Double, seconds: Double, units: Units) -> Double? {
        guard meters >= RunRules.minSaveMeters else { return nil }
        return pace(meters: meters, seconds: seconds, perUnit: unitMeters(units))
    }

    /// Moving time at a given cumulative distance, interpolated.
    static func timeAt(_ s: [RunSample], distance: Double) -> Double {
        guard let first = s.first, let last = s.last else { return 0 }
        if distance <= first.d { return first.m }
        if distance >= last.d { return last.m }
        var lo = 0, hi = s.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if s[mid].d < distance { lo = mid + 1 } else { hi = mid }
        }
        let b = s[lo], a = s[max(0, lo - 1)]
        let span = b.d - a.d
        return span > 0 ? a.m + (b.m - a.m) * (distance - a.d) / span : b.m
    }

    /// One split per full unit, plus the unfinished last one when it is at least 10 m.
    static func splits(_ s: [RunSample], unitMeters unit: Double) -> [RunSplit] {
        guard let first = s.first, let last = s.last, unit > 0 else { return [] }
        var out: [RunSplit] = []
        var prev = first.m
        var k = 1
        while Double(k) * unit <= last.d {
            let t = timeAt(s, distance: Double(k) * unit)
            out.append(RunSplit(index: k, fraction: 1, seconds: t - prev))
            prev = t
            k += 1
        }
        let rest = last.d - Double(k - 1) * unit
        if rest >= RunRules.minSaveMeters {
            out.append(RunSplit(index: k, fraction: rest / unit, seconds: last.m - prev))
        }
        return out
    }

    /// Fastest continuous stretch of `length` metres (interpolated), in seconds.
    static func fastest(_ s: [RunSample], length: Double) -> Double? {
        guard let first = s.first, let last = s.last, last.d - first.d >= length else { return nil }
        var best = Double.infinity
        for p in s {
            if p.d + length <= last.d { best = min(best, timeAt(s, distance: p.d + length) - p.m) }
            if p.d - length >= first.d { best = min(best, p.m - timeAt(s, distance: p.d - length)) }
        }
        return best.isFinite && best > 0 ? best : nil
    }

    /// Every best effort of one run (seconds, or metres for `.longest`).
    static func efforts(of run: RunRecord) -> [RunBest: Double] {
        var out: [RunBest: Double] = [:]
        if run.meters >= RunRules.minSaveMeters { out[.longest] = run.meters }
        if let s = run.series, s.count > 1 {
            for b in RunBest.allCases {
                if let len = b.meters, let t = fastest(s, length: len) { out[b] = t }
            }
        }
        return out
    }

    /// Personal bests across runs: lowest time per fastest-X, highest distance for longest.
    static func personalBests(_ runs: [RunRecord]) -> [RunBest: Double] {
        var out: [RunBest: Double] = [:]
        for r in runs {
            for (b, v) in efforts(of: r) {
                if let cur = out[b] {
                    out[b] = b == .longest ? max(cur, v) : min(cur, v)
                } else { out[b] = v }
            }
        }
        return out
    }

    /// Bests `run` sets compared with `previous` runs. Needs an earlier value to beat.
    static func newBests(_ run: RunRecord, previous: [RunRecord]) -> [RunBest] {
        let old = personalBests(previous)
        let mine = efforts(of: run)
        return RunBest.allCases.filter { b in
            guard let m = mine[b], let o = old[b] else { return false }
            return b == .longest ? m > o : m < o
        }
    }

    static func calories(weightKg: Double, meters: Double) -> Int { Int((weightKg * meters / 1000).rounded()) }
}

// MARK: - Formatting

nonisolated enum RunFormat {
    static func duration(_ seconds: Double) -> String {
        let t = max(0, Int(seconds.rounded(.down)))
        let h = t / 3600, m = (t % 3600) / 60, s = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    static func spokenDuration(_ seconds: Double) -> String {
        let t = max(0, Int(seconds.rounded(.down)))
        let h = t / 3600, m = (t % 3600) / 60, s = t % 60
        var parts: [String] = []
        if h > 0 { parts.append("\(h) \(h == 1 ? "hour" : "hours")") }
        if m > 0 { parts.append("\(m) \(m == 1 ? "minute" : "minutes")") }
        if s > 0 || parts.isEmpty { parts.append("\(s) \(s == 1 ? "second" : "seconds")") }
        return parts.joined(separator: " ")
    }

    static func pace(_ seconds: Double?) -> String {
        guard let seconds else { return "–" }
        let t = Int(seconds.rounded())
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    static func spokenPace(_ seconds: Double?, _ units: Units) -> String {
        guard let seconds else { return "not available yet" }
        let t = Int(seconds.rounded())
        return "\(t / 60) minutes \(t % 60) seconds per \(units == .imperial ? "mile" : "kilometre")"
    }

    static func distance(_ meters: Double, _ units: Units) -> String {
        (meters / RunMath.unitMeters(units)).formatted(.number.precision(.fractionLength(2)))
    }

    static func unit(_ units: Units) -> String { units == .imperial ? "mi" : "km" }
}

// MARK: - Engine

/// Turns GPS fixes into distance. Pure and `Codable` so an interrupted run can be saved and resumed.
nonisolated struct RunEngine: Codable, Sendable {
    struct Point: Codable, Sendable, Hashable {
        var lat: Double, lon: Double
        /// Cumulative distance (m) and moving seconds at this point.
        var d: Double, m: Double
        /// Unix time of the fix.
        var time: Double
        var seg: Int
    }

    enum Outcome { case ignored, accepted, jitter, jump }

    private(set) var points: [Point] = []
    private(set) var distance: Double = 0
    private var segment = 0
    private var needsSegmentStart = true

    var isEmpty: Bool { points.isEmpty }
    var startTime: Double? { points.first?.time }
    var last: Point? { points.last }
    var samples: [RunSample] { points.map { RunSample(d: $0.d, m: $0.m) } }

    /// The next accepted fix begins a new segment: no distance is counted across the gap.
    mutating func beginNewSegment() { needsSegmentStart = true }

    @discardableResult
    mutating func ingest(lat: Double, lon: Double, accuracy: Double, time: Double, moving: Double) -> Outcome {
        guard accuracy >= 0, accuracy <= RunRules.maxAccuracy else { return .ignored }
        if let last = points.last, !needsSegmentStart {
            let dt = time - last.time
            guard dt > 0 else { return .ignored }
            let step = RunMath.haversine(last.lat, last.lon, lat, lon)
            if step / dt > RunRules.maxSpeed { return .jump }
            if step < RunRules.minStep { return .jitter }
            distance += step
        } else if !points.isEmpty {
            segment += 1
        }
        needsSegmentStart = false
        points.append(Point(lat: lat, lon: lon, d: distance, m: moving, time: time, seg: segment))
        return .accepted
    }

    /// Distance covered in the last `seconds` before `now` (nil when the run is younger than that).
    func movedRecently(now: Double, seconds: Double) -> Double? {
        guard let base = points.last(where: { $0.time <= now - seconds }) else { return nil }
        return distance - base.d
    }

    /// Pace over the last 30 s of moving time.
    func currentPace(movingNow: Double, units: Units) -> Double? {
        guard let last = points.last else { return nil }
        let from = movingNow - RunRules.currentPaceWindow
        guard let base = points.first(where: { $0.m >= from }) else { return nil }
        let dd = last.d - base.d
        let dm = last.m - base.m
        guard dd >= RunRules.minSaveMeters, dm > 0 else { return nil }
        return RunMath.pace(meters: dd, seconds: dm, units: units)
    }

    /// Thinned samples, capped so an ultra does not make a huge record.
    func thinnedSamples(minGap: Double = 5, cap: Int = 3000) -> [RunSample] {
        var out: [RunSample] = []
        for p in points {
            if let l = out.last, p.d - l.d < minGap { continue }
            out.append(RunSample(d: p.d, m: p.m))
        }
        if let lastP = points.last, out.last?.d != lastP.d { out.append(RunSample(d: lastP.d, m: lastP.m)) }
        guard out.count > cap else { return out }
        let stride = Int((Double(out.count) / Double(cap)).rounded(.up))
        var thin = out.enumerated().filter { $0.offset % stride == 0 }.map(\.element)
        if let l = out.last, thin.last != l { thin.append(l) }
        return thin
    }

    /// Route for the map. With `hideEnds`, the first and last 200 m are left off (nothing when < 400 m).
    func route(hideEnds: Bool, cap: Int = 1500) -> [RunCoord] {
        guard let t0 = startTime else { return [] }
        var pts = points
        if hideEnds {
            guard distance >= RunRules.trimMeters * 2 else { return [] }
            pts = points.filter { $0.d >= RunRules.trimMeters && $0.d <= distance - RunRules.trimMeters }
        }
        var out: [RunCoord] = []
        var prev: Point?
        for p in pts {
            if let q = prev, RunMath.haversine(q.lat, q.lon, p.lat, p.lon) < 5 { continue }
            out.append(RunCoord(lat: p.lat, lon: p.lon, t: p.time - t0))
            prev = p
        }
        guard out.count > cap else { return out }
        let stride = Int((Double(out.count) / Double(cap)).rounded(.up))
        return out.enumerated().filter { $0.offset % stride == 0 }.map(\.element)
    }

    func record(date: Date, moving: Double, hideEnds: Bool, source: String) -> RunRecord? {
        guard distance >= RunRules.minSaveMeters else { return nil }
        return RunRecord(date: date, miles: distance / RunRules.mileM, durationSeconds: Int(moving.rounded()),
                         distanceM: distance, series: thinnedSamples(), route: route(hideEnds: hideEnds), source: source)
    }
}

// MARK: - GPX import

nonisolated enum RunImportError: LocalizedError {
    case tooBig, tooManyPoints, noTimedRoute, unreadable, tooShort

    var errorDescription: String? {
        switch self {
        case .tooBig: "That file is too big. Please pick a GPX file under 10 MB."
        case .tooManyPoints: "That track has too many points to import."
        case .noTimedRoute: "We couldn't find a timed route in that file. Try exporting it again, or add the run by hand."
        case .unreadable: "That file isn't a GPX file we can read."
        case .tooShort: "That run was too short to save."
        }
    }
}

nonisolated enum GPXImporter {
    private struct Pt { var lat: Double; var lon: Double; var time: Double? }

    private final class Parser: NSObject, XMLParserDelegate {
        var segments: [[Pt]] = []
        var sawGPX = false
        var count = 0
        var overflow = false
        private var cur: [Pt]?
        private var lat = 0.0, lon = 0.0
        private var inPoint = false, inTime = false
        private var text = ""
        private var time: Double?
        private var depth = 0

        static let iso: ISO8601DateFormatter = {
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
        }()
        static let isoPlain = ISO8601DateFormatter()

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
            depth += 1
            let n = name.lowercased()
            if depth == 1 { sawGPX = (n == "gpx") }
            switch n {
            case "trkseg": cur = []
            case "trkpt":
                if cur == nil { cur = [] }
                inPoint = true; time = nil
                lat = Double(a["lat"] ?? "") ?? .nan; lon = Double(a["lon"] ?? "") ?? .nan
            case "time" where inPoint: inTime = true; text = ""
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters s: String) { if inTime { text += s } }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            depth -= 1
            switch name.lowercased() {
            case "time" where inTime:
                inTime = false
                let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                time = (Self.iso.date(from: t) ?? Self.isoPlain.date(from: t))?.timeIntervalSince1970
            case "trkpt":
                inPoint = false
                count += 1
                if count > RunRules.maxGPXPoints { overflow = true; parser.abortParsing(); return }
                if lat.isFinite, lon.isFinite, abs(lat) <= 90, abs(lon) <= 180 { cur?.append(Pt(lat: lat, lon: lon, time: time)) }
            case "trkseg":
                if let c = cur { segments.append(c) }
                cur = nil
            default: break
            }
        }
    }

    static func parse(_ data: Data, hideEnds: Bool) throws -> RunRecord {
        guard data.count <= RunRules.maxFileBytes else { throw RunImportError.tooBig }
        let head = String(decoding: data.prefix(64 * 1024), as: UTF8.self)
        if head.range(of: "<!DOCTYPE", options: .caseInsensitive) != nil || head.range(of: "<!ENTITY", options: .caseInsensitive) != nil {
            throw RunImportError.unreadable
        }
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        let delegate = Parser()
        parser.delegate = delegate
        let ok = parser.parse()
        if delegate.overflow { throw RunImportError.tooManyPoints }
        guard ok, delegate.sawGPX else { throw RunImportError.unreadable }

        var engine = RunEngine()
        var moving = 0.0
        var first: Double?
        var timed = 0
        for seg in delegate.segments {
            engine.beginNewSegment()
            var prev: Double?
            for p in seg {
                guard let t = p.time else { continue }
                timed += 1
                if first == nil { first = t }
                if let pt = prev, t > pt { moving += t - pt }
                prev = t
                engine.ingest(lat: p.lat, lon: p.lon, accuracy: 0, time: t, moving: moving)
            }
        }
        guard timed >= 2, let start = first else { throw RunImportError.noTimedRoute }
        guard let rec = engine.record(date: Date(timeIntervalSince1970: start), moving: moving, hideEnds: hideEnds, source: "gpx"),
              rec.durationSeconds > 0 else { throw RunImportError.tooShort }
        return rec
    }
}
