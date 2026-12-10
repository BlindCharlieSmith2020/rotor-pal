// SPDX-License-Identifier: GPL-2.0-or-later
// Haptic and spoken feedback.

import AVFoundation
import CoreHaptics
import GameController
import RotorPalCore
import SwiftUI
import UIKit

/// Plays Core Haptics patterns on the device's Taptic Engine and/or on a connected game controller.
/// Controller haptics can be sent to the left handle (heavy), the right handle (sharp) or both.
@MainActor
final class Haptics: ObservableObject {
    static let shared = Haptics()

    enum Source: Equatable { case device, controller(String), none }

    @Published var library: HapticLibrary { didSet { scheduleSave() } }
    @Published private(set) var deviceHasHaptics = false
    @Published private(set) var controllerName: String?
    @Published private(set) var controllerHasHaptics = false

    private var deviceEngine: CHHapticEngine?
    private var controllerEngines: [ControllerMotor: CHHapticEngine] = [:]
    private var saveTask: Task<Void, Never>?

    private static var libraryURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("haptics.json")
    }

    private init() {
        if let data = try? Data(contentsOf: Self.libraryURL), let lib = try? JSONDecoder().decode(HapticLibrary.self, from: data) {
            library = lib
        } else {
            library = HapticLibrary()
            // Carry over the old on/off and strength settings from 1.0.
            if let on = UserDefaults.standard.object(forKey: "hapticsOn") as? Bool { library.settings.enabled = on }
            if let s = UserDefaults.standard.object(forKey: "hapticStrength") as? Double { library.settings.overallIntensity = s }
        }
        configure()
        let center = NotificationCenter.default
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.configure() }
            }
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.restartEngines() }
        }
    }

    var settings: HapticSettings {
        get { library.settings }
        set { library.settings = newValue }
    }

    // Old call sites in 1.0 used these.
    var enabled: Bool {
        get { library.settings.enabled }
        set { library.settings.enabled = newValue }
    }
    var strength: Double {
        get { library.settings.overallIntensity }
        set { library.settings.overallIntensity = newValue }
    }

    var statusText: String {
        var parts: [String] = []
        if deviceHasHaptics {
            parts.append(settings.useDevice ? "This device's Taptic Engine is available and switched on." : "This device's Taptic Engine is available but switched off in Rotor Pal.")
        } else {
            parts.append("This device has no Taptic Engine. iPads don't have one.")
        }
        if let controllerName {
            if controllerHasHaptics {
                parts.append(settings.useController ? "Your \(controllerName) supports haptics and is switched on." : "Your \(controllerName) supports haptics but is switched off in Rotor Pal.")
            } else {
                parts.append("Your \(controllerName) doesn't offer haptics to apps.")
            }
        } else {
            parts.append("No game controller is connected.")
        }
        return parts.joined(separator: " ")
    }

    func configure() {
        deviceEngine?.stop(completionHandler: nil)
        deviceEngine = nil
        for e in controllerEngines.values { e.stop(completionHandler: nil) }
        controllerEngines = [:]

        deviceHasHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        if deviceHasHaptics, let e = try? CHHapticEngine() {
            deviceEngine = e
        }
        let controller = GCController.controllers().first { $0.haptics != nil } ?? GCController.controllers().first
        controllerName = controller.map { $0.vendorName ?? "game controller" }
        controllerHasHaptics = controller?.haptics != nil
        if let haptics = controller?.haptics {
            if let all = haptics.createEngine(withLocality: .default) { controllerEngines[.both] = all }
            if let left = haptics.createEngine(withLocality: .leftHandle) { controllerEngines[.left] = left }
            if let right = haptics.createEngine(withLocality: .rightHandle) { controllerEngines[.right] = right }
        }
        restartEngines()
    }

    private func restartEngines() {
        for e in [deviceEngine].compactMap({ $0 }) + Array(controllerEngines.values) {
            e.playsHapticsOnly = true
            e.resetHandler = { [weak e] in try? e?.start() }
            try? e.start()
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled, let self, let data = try? JSONEncoder().encode(self.library) else { return }
            try? data.write(to: Self.libraryURL, options: .atomic)
        }
    }

    // MARK: Playing

    private func chEvents(_ specs: [HapticEventSpec]) -> [CHHapticEvent] {
        specs.map { s in
            let params = [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(s.intensity)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(s.sharpness)),
            ]
            if s.kind == .continuous {
                return CHHapticEvent(eventType: .hapticContinuous, parameters: params, relativeTime: s.time, duration: max(s.duration, 0.01))
            }
            return CHHapticEvent(eventType: .hapticTransient, parameters: params, relativeTime: s.time)
        }
    }

    private func start(_ specs: [HapticEventSpec], on engine: CHHapticEngine?) {
        guard let engine, !specs.isEmpty else { return }
        do {
            let pattern = try CHHapticPattern(events: chEvents(specs), parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try engine.start()
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Haptics are a bonus; never interrupt practice because of them.
        }
    }

    /// Plays events for a cue, applying the cue's intensity and sharpness, overall intensity and motor choice.
    func play(cue: HapticCue, events: [HapticEventSpec], ignoreEnabled: Bool = false) {
        let s = settings
        guard s.enabled || ignoreEnabled else { return }
        let cueSettings = s[cue]
        var pattern = HapticPattern(name: "", events: events)
        if let custom = library.pattern(cueSettings.patternID) { pattern = custom }
        pattern = pattern.scaled(intensity: cueSettings.intensity * s.overallIntensity, sharpness: cueSettings.sharpness)
        if s.useDevice { start(pattern.events, on: deviceEngine) }
        if s.useController {
            let engine = controllerEngines[cueSettings.motor] ?? controllerEngines[.both]
            start(pattern.events, on: engine)
        }
    }

    /// Plays a saved pattern as it is, on the chosen outputs.
    func play(pattern: HapticPattern, motor: ControllerMotor = .both) {
        let scaled = pattern.scaled(intensity: settings.overallIntensity, sharpness: 1)
        if settings.useDevice { start(scaled.events, on: deviceEngine) }
        if settings.useController { start(scaled.events, on: controllerEngines[motor] ?? controllerEngines[.both]) }
    }

    /// Plays a pattern only on one output, for testing.
    func test(pattern: HapticPattern, controller motor: ControllerMotor?, device: Bool) {
        if device { start(pattern.events, on: deviceEngine) }
        if let motor { start(pattern.events, on: controllerEngines[motor] ?? controllerEngines[.both]) }
    }

    // MARK: Named cues (built-in shapes, used unless a saved pattern is assigned)

    private func tick(_ time: TimeInterval, _ intensity: Double, _ sharpness: Double) -> HapticEventSpec {
        HapticEventSpec(time: time, kind: .transient, intensity: intensity, sharpness: sharpness)
    }

    private func buzz(_ time: TimeInterval, _ duration: TimeInterval, _ intensity: Double, _ sharpness: Double) -> HapticEventSpec {
        HapticEventSpec(time: time, kind: .continuous, duration: duration, intensity: intensity, sharpness: sharpness)
    }

    func fingerDown(count: Int) { play(cue: .fingerDown, events: [tick(0, 0.35 + 0.1 * Double(min(count, 5)), 0.9)]) }

    func keyPress(isModifier: Bool) { play(cue: .keys, events: [tick(0, isModifier ? 0.4 : 0.7, isModifier ? 0.3 : 0.8)]) }

    func success() { play(cue: .success, events: [tick(0, 0.6, 0.5), tick(0.09, 0.8, 0.8), tick(0.18, 1.0, 1.0)]) }

    func miss() { play(cue: .miss, events: [tick(0, 0.9, 0.1), tick(0.14, 0.7, 0.05)]) }

    func preview() { play(cue: .success, events: [tick(0, 0.8, 0.6), buzz(0.08, 0.12, 0.5, 0.3)]) }

    static func cue(for g: RecognizedGesture) -> HapticCue {
        switch g.kind {
        case .rotate, .pinch: return .rotor
        case .swipe, .drag, .scrub: return .swipes
        default: return .taps
        }
    }

    /// A pattern that reflects the shape of a recognised gesture: one click per finger per tap,
    /// rising ramps for swipes up or right, falling ramps for down or left, a ratchet for the rotor, and so on.
    func builtInShape(for g: RecognizedGesture) -> [HapticEventSpec] {
        var events: [HapticEventSpec] = []
        let fingers = max(1, g.fingers)
        switch g.kind {
        case .tap, .tapAndHold:
            let taps = g.kind == .tapAndHold ? max(1, g.taps - 1) : max(1, g.taps)
            for t in 0..<taps {
                for f in 0..<fingers { events.append(tick(Double(t) * 0.13 + Double(f) * 0.03, 0.6 + 0.08 * Double(f), 0.85)) }
            }
            if g.kind == .tapAndHold { events.append(buzz(Double(taps) * 0.13, 0.45, 0.6, 0.3)) }
        case .hold:
            events.append(buzz(0, 0.5, 0.55, 0.2))
        case .swipe:
            let rising = g.direction == .up || g.direction == .right
            let steps = 4 + fingers
            for i in 0..<steps {
                let level = Double(i + 1) / Double(steps)
                events.append(tick(Double(i) * 0.035, rising ? 0.3 + 0.7 * level : 1.0 - 0.7 * level + 0.1, 0.4 + 0.15 * Double(fingers)))
            }
        case .drag:
            events.append(buzz(0, 0.25, 0.4, 0.2))
        case .scrub:
            for i in 0..<5 { events.append(tick(Double(i) * 0.06, i % 2 == 0 ? 1.0 : 0.5, 0.6)) }
        case .rotate:
            let clockwise = g.clockwise ?? true
            for i in 0..<6 { events.append(tick(Double(i) * 0.05, clockwise ? 0.5 + Double(i) * 0.08 : 0.9 - Double(i) * 0.08, 1.0)) }
        case .pinch:
            for i in 0..<4 { events.append(tick(Double(i) * 0.05, 0.6, (g.closing ?? true) ? 0.9 - Double(i) * 0.2 : 0.3 + Double(i) * 0.2)) }
        case .splitTap:
            events.append(buzz(0, 0.18, 0.4, 0.2))
            events.append(tick(0.2, 1.0, 0.9))
        }
        return events
    }

    func play(gesture g: RecognizedGesture) {
        play(cue: Self.cue(for: g), events: builtInShape(for: g))
    }
}

/// Speaks feedback. With VoiceOver running it uses announcements so VoiceOver's own voice and rate are used;
/// otherwise it uses the system speech synthesiser.
@MainActor
final class Announcer {
    static let shared = Announcer()
    private let synthesizer = AVSpeechSynthesizer()

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "speechFeedback") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "speechFeedback") }
    }

    func say(_ text: String, interrupt: Bool = true) {
        guard enabled, !text.isEmpty else { return }
        if UIAccessibility.isVoiceOverRunning {
            let attributed = NSAttributedString(string: text, attributes: [
                .accessibilitySpeechQueueAnnouncement: NSNumber(value: !interrupt),
                .accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.high,
            ])
            UIAccessibility.post(notification: .announcement, argument: attributed)
        } else {
            if interrupt { synthesizer.stopSpeaking(at: .immediate) }
            synthesizer.speak(AVSpeechUtterance(string: text))
        }
    }
}

extension View {
    /// Marks a text view as a heading for VoiceOver's Headings rotor.
    func heading() -> some View { accessibilityAddTraits(.isHeader) }
}
