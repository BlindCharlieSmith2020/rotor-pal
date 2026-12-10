// SPDX-License-Identifier: GPL-2.0-or-later
// Haptic pattern library, event assignments, controller motor choices and AHAP import/export.
// Everything here is plain data so it can be tested on any platform.

import Foundation

public enum HapticEventKind: String, Codable, CaseIterable {
    case transient, continuous
}

/// One vibration in a pattern. Times are seconds from the start of the pattern.
public struct HapticEventSpec: Codable, Equatable, Hashable, Identifiable {
    /// Only used to tell rows apart in the editor; not saved.
    public var id = UUID()
    public var time: Double
    public var kind: HapticEventKind
    public var duration: Double
    public var intensity: Double
    public var sharpness: Double

    public init(time: Double, kind: HapticEventKind = .transient, duration: Double = 0, intensity: Double = 1, sharpness: Double = 0.5) {
        self.time = max(0, time.isFinite ? time : 0)
        self.kind = kind
        self.duration = max(0, duration.isFinite ? duration : 0)
        self.intensity = HapticMath.clamp01(intensity)
        self.sharpness = HapticMath.clamp01(sharpness)
    }

    enum CodingKeys: String, CodingKey { case time, kind, duration, intensity, sharpness }
    public static func == (a: HapticEventSpec, b: HapticEventSpec) -> Bool {
        a.time == b.time && a.kind == b.kind && a.duration == b.duration && a.intensity == b.intensity && a.sharpness == b.sharpness
    }
    public func hash(into hasher: inout Hasher) { hasher.combine(time); hasher.combine(kind); hasher.combine(duration) }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init(time: c.value(.time, 0.0), kind: c.value(.kind, .transient), duration: c.value(.duration, 0.0),
                  intensity: c.value(.intensity, 1.0), sharpness: c.value(.sharpness, 0.5))
    }
}

public enum HapticMath {
    public static func clamp01(_ v: Double) -> Double { v.isFinite ? min(max(v, 0), 1) : 0 }
    /// Rounds to milliseconds.
    public static func ms(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
}

public struct HapticPattern: Codable, Equatable, Identifiable, Hashable {
    public var id: UUID
    public var name: String
    public var events: [HapticEventSpec]
    /// Built-in patterns can't be deleted, but they can be copied.
    public var builtIn: Bool

    public init(id: UUID = UUID(), name: String, events: [HapticEventSpec], builtIn: Bool = false) {
        self.id = id; self.name = name; self.events = events.sorted { $0.time < $1.time }; self.builtIn = builtIn
    }

    enum CodingKeys: String, CodingKey { case id, name, events, builtIn }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID())
        name = c.value(.name, "Untitled")
        events = c.value(.events, [HapticEventSpec]()).sorted { $0.time < $1.time }
        builtIn = c.value(.builtIn, false)
    }

    public var duration: Double {
        events.map { $0.time + ($0.kind == .continuous ? $0.duration : 0) }.max() ?? 0
    }

    /// A spoken description of the rhythm, e.g. "3 taps, 0.6 seconds".
    public var summary: String {
        let taps = events.filter { $0.kind == .transient }.count
        let buzzes = events.count - taps
        var parts: [String] = []
        if taps > 0 { parts.append(taps == 1 ? "1 tap" : "\(taps) taps") }
        if buzzes > 0 { parts.append(buzzes == 1 ? "1 buzz" : "\(buzzes) buzzes") }
        if parts.isEmpty { return "empty" }
        return parts.joined(separator: ", ") + String(format: ", %.1f seconds", duration)
    }

    /// Applies multipliers for intensity and sharpness.
    public func scaled(intensity: Double, sharpness: Double) -> HapticPattern {
        var p = self
        p.events = events.map { e in
            var e = e
            e.intensity = HapticMath.clamp01(e.intensity * intensity)
            e.sharpness = HapticMath.clamp01(e.sharpness * sharpness)
            return e
        }
        return p
    }
}

/// Events in Rotor Pal that play a haptic.
public enum HapticCue: String, Codable, CaseIterable, Identifiable {
    case success, miss, taps, swipes, rotor, fingerDown, keys
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .success: return "Success (right answer)"
        case .miss: return "Miss (wrong answer)"
        case .taps: return "Taps"
        case .swipes: return "Swipes, drags and scrubs"
        case .rotor: return "Rotor twist and pinch"
        case .fingerDown: return "Finger touches the pad"
        case .keys: return "Keyboard and controller buttons"
        }
    }
}

public enum ControllerMotor: String, Codable, CaseIterable, Identifiable {
    case left, right, both
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .left: return "Left motor, heavy"
        case .right: return "Right motor, sharp"
        case .both: return "Both motors"
        }
    }
}

/// Settings for one cue.
public struct CueSettings: Codable, Equatable {
    /// nil means "use Rotor Pal's built-in shape for this cue". Otherwise an id from the pattern library.
    public var patternID: UUID?
    /// Multipliers, 0 to 1.
    public var intensity: Double
    public var sharpness: Double
    public var motor: ControllerMotor

    public init(patternID: UUID? = nil, intensity: Double = 1, sharpness: Double = 1, motor: ControllerMotor = .both) {
        self.patternID = patternID; self.intensity = intensity; self.sharpness = sharpness; self.motor = motor
    }
    enum CodingKeys: String, CodingKey { case patternID, intensity, sharpness, motor }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        patternID = c.value(.patternID, nil as UUID?)
        intensity = c.value(.intensity, 1.0); sharpness = c.value(.sharpness, 1.0); motor = c.value(.motor, .both)
    }
}

public struct HapticSettings: Codable, Equatable {
    public var enabled: Bool
    /// Overall intensity, 0 to 1.
    public var overallIntensity: Double
    public var useDevice: Bool
    public var useController: Bool
    public var cues: [HapticCue: CueSettings]

    public init(enabled: Bool = true, overallIntensity: Double = 1, useDevice: Bool = true, useController: Bool = true, cues: [HapticCue: CueSettings] = [:]) {
        self.enabled = enabled; self.overallIntensity = overallIntensity; self.useDevice = useDevice; self.useController = useController; self.cues = cues
    }

    enum CodingKeys: String, CodingKey { case enabled, overallIntensity, useDevice, useController, cues }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        enabled = c.value(.enabled, true)
        overallIntensity = c.value(.overallIntensity, 1.0)
        useDevice = c.value(.useDevice, true)
        useController = c.value(.useController, true)
        let pairs = c.value(.cues, [String: CueSettings]())
        var out: [HapticCue: CueSettings] = [:]
        for (k, v) in pairs { if let cue = HapticCue(rawValue: k) { out[cue] = v } }
        cues = out
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(enabled, forKey: .enabled)
        try c.encode(overallIntensity, forKey: .overallIntensity)
        try c.encode(useDevice, forKey: .useDevice)
        try c.encode(useController, forKey: .useController)
        var pairs: [String: CueSettings] = [:]
        for (k, v) in cues { pairs[k.rawValue] = v }
        try c.encode(pairs, forKey: .cues)
    }

    public subscript(cue: HapticCue) -> CueSettings {
        get { cues[cue] ?? CueSettings() }
        set { cues[cue] = newValue }
    }
}

/// Turns touch down/up times recorded on a pad into a pattern.
public struct RhythmRecorder {
    public struct Touch: Equatable {
        public var down: Double
        public var up: Double?
        public init(down: Double, up: Double? = nil) { self.down = down; self.up = up }
    }
    public private(set) var start: Double?
    public private(set) var touches: [Touch] = []
    /// Holds shorter than this become a tap; longer ones become a buzz of that length.
    public var tapThreshold: Double = 0.12

    public init() {}

    public var isRecording: Bool { start != nil }
    public var touchCount: Int { touches.count }

    public mutating func begin(at t: Double) { start = t; touches = [] }

    public mutating func touchDown(at t: Double) {
        guard let start else { return }
        touches.append(Touch(down: max(0, t - start)))
    }

    public mutating func touchUp(at t: Double) {
        guard let start, let i = touches.lastIndex(where: { $0.up == nil }) else { return }
        touches[i].up = max(0, t - start)
    }

    /// Finishes and returns the events. Any finger still down ends at the finish time.
    public mutating func finish(at t: Double, intensity: Double = 1, sharpness: Double = 0.6) -> [HapticEventSpec] {
        guard let start else { return [] }
        let end = max(0, t - start)
        var events: [HapticEventSpec] = []
        for touch in touches {
            let up = touch.up ?? end
            let length = max(0, up - touch.down)
            if length < tapThreshold {
                events.append(HapticEventSpec(time: HapticMath.ms(touch.down), kind: .transient, intensity: intensity, sharpness: sharpness))
            } else {
                events.append(HapticEventSpec(time: HapticMath.ms(touch.down), kind: .continuous, duration: HapticMath.ms(length), intensity: intensity, sharpness: sharpness))
            }
        }
        self.start = nil
        touches = []
        return events.sorted { $0.time < $1.time }
    }

    public mutating func cancel() { start = nil; touches = [] }
}

public enum BuiltInPatterns {
    static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "B0000000-0000-4000-8000-%012d", n))! }

    public static let all: [HapticPattern] = [
        HapticPattern(id: id(1), name: "Success chime", events: [
            HapticEventSpec(time: 0, intensity: 0.6, sharpness: 0.5),
            HapticEventSpec(time: 0.09, intensity: 0.8, sharpness: 0.8),
            HapticEventSpec(time: 0.18, intensity: 1.0, sharpness: 1.0)], builtIn: true),
        HapticPattern(id: id(2), name: "Miss thud", events: [
            HapticEventSpec(time: 0, intensity: 0.9, sharpness: 0.1),
            HapticEventSpec(time: 0.14, intensity: 0.7, sharpness: 0.05)], builtIn: true),
        HapticPattern(id: id(3), name: "Heartbeat", events: [
            HapticEventSpec(time: 0, kind: .continuous, duration: 0.12, intensity: 0.9, sharpness: 0.2),
            HapticEventSpec(time: 0.2, kind: .continuous, duration: 0.18, intensity: 0.7, sharpness: 0.2)], builtIn: true),
        HapticPattern(id: id(4), name: "SOS", events: sos(), builtIn: true),
        HapticPattern(id: id(5), name: "Rising steps", events: (0..<5).map {
            HapticEventSpec(time: Double($0) * 0.08, intensity: 0.3 + 0.175 * Double($0), sharpness: 0.3 + 0.15 * Double($0))
        }, builtIn: true),
    ]

    static func sos() -> [HapticEventSpec] {
        var e: [HapticEventSpec] = []
        var t = 0.0
        for long in [false, true, false] {
            for _ in 0..<3 {
                if long {
                    e.append(HapticEventSpec(time: t, kind: .continuous, duration: 0.3, intensity: 1, sharpness: 0.5))
                    t += 0.42
                } else {
                    e.append(HapticEventSpec(time: t, intensity: 1, sharpness: 0.8))
                    t += 0.16
                }
            }
            t += 0.25
        }
        return e
    }
}

// MARK: - AHAP (Apple Haptic and Audio Pattern) files

public enum AHAPError: Error, LocalizedError, Equatable {
    case notAHAP
    case noHapticEvents
    public var errorDescription: String? {
        switch self {
        case .notAHAP: return "That file isn't an AHAP haptic pattern."
        case .noHapticEvents: return "That AHAP file has no haptic events. It may only contain sounds."
        }
    }
}

public enum AHAP {
    /// Writes an AHAP JSON file that Core Haptics and other haptic tools can read.
    public static func encode(_ pattern: HapticPattern) throws -> Data {
        var items: [[String: Any]] = []
        for e in pattern.events {
            var event: [String: Any] = [
                "Time": HapticMath.ms(e.time),
                "EventType": e.kind == .transient ? "HapticTransient" : "HapticContinuous",
                "EventParameters": [
                    ["ParameterID": "HapticIntensity", "ParameterValue": HapticMath.ms(e.intensity)],
                    ["ParameterID": "HapticSharpness", "ParameterValue": HapticMath.ms(e.sharpness)],
                ],
            ]
            if e.kind == .continuous { event["EventDuration"] = HapticMath.ms(max(e.duration, 0.01)) }
            items.append(["Event": event])
        }
        let root: [String: Any] = [
            "Version": 1.0,
            "Metadata": ["Project": pattern.name, "Description": "Made with Rotor Pal"],
            "Pattern": items,
        ]
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    /// Reads haptic events from an AHAP file. Audio events are skipped.
    public static func decode(_ data: Data, fallbackName: String = "Imported pattern") throws -> HapticPattern {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["Pattern"] as? [[String: Any]] else { throw AHAPError.notAHAP }
        var events: [HapticEventSpec] = []
        for item in items {
            guard let event = item["Event"] as? [String: Any], let type = event["EventType"] as? String else { continue }
            let kind: HapticEventKind
            switch type {
            case "HapticTransient": kind = .transient
            case "HapticContinuous": kind = .continuous
            default: continue
            }
            var intensity = 1.0, sharpness = 0.5
            for p in (event["EventParameters"] as? [[String: Any]]) ?? [] {
                guard let pid = p["ParameterID"] as? String, let v = number(p["ParameterValue"]) else { continue }
                if pid == "HapticIntensity" { intensity = v }
                if pid == "HapticSharpness" { sharpness = v }
            }
            events.append(HapticEventSpec(time: number(event["Time"]) ?? 0, kind: kind,
                                          duration: number(event["EventDuration"]) ?? (kind == .continuous ? 0.1 : 0),
                                          intensity: intensity, sharpness: sharpness))
        }
        guard !events.isEmpty else { throw AHAPError.noHapticEvents }
        let project = (root["Metadata"] as? [String: Any])?["Project"] as? String
        let name = (project?.isEmpty == false) ? project! : fallbackName
        return HapticPattern(name: name, events: events)
    }

    static func number(_ any: Any?) -> Double? {
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String { return Double(s) }
        return nil
    }

    public static func fileName(for pattern: HapticPattern) -> String {
        let safe = pattern.name.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        return (safe.isEmpty ? "RotorPal-pattern" : safe) + ".ahap"
    }
}

public struct HapticLibrary: Codable, Equatable {
    public var patterns: [HapticPattern]
    public var settings: HapticSettings

    public init(patterns: [HapticPattern] = BuiltInPatterns.all, settings: HapticSettings = HapticSettings()) {
        self.patterns = patterns; self.settings = settings
    }

    enum CodingKeys: String, CodingKey { case patterns, settings }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        patterns = c.value(.patterns, BuiltInPatterns.all)
        settings = c.value(.settings, HapticSettings())
        for b in BuiltInPatterns.all where !patterns.contains(where: { $0.id == b.id }) { patterns.append(b) }
    }

    public func pattern(_ id: UUID?) -> HapticPattern? { id.flatMap { i in patterns.first { $0.id == i } } }
}
