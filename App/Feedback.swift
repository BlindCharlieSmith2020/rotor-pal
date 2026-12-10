// SPDX-License-Identifier: GPL-2.0-or-later
// Haptic and spoken feedback.

import AVFoundation
import CoreHaptics
import GameController
import RotorPalCore
import SwiftUI
import UIKit

/// Plays Core Haptics patterns on the device's own Taptic Engine, or on a connected game controller
/// that supports haptics (iPads have no Taptic Engine of their own).
@MainActor
final class Haptics: ObservableObject {
    static let shared = Haptics()

    enum Source: Equatable { case device, controller(String), none }

    @Published private(set) var source: Source = .none
    @Published var enabled: Bool { didSet { UserDefaults.standard.set(enabled, forKey: "hapticsOn") } }
    @Published var strength: Double { didSet { UserDefaults.standard.set(strength, forKey: "hapticStrength") } }

    private var engine: CHHapticEngine?

    private init() {
        enabled = UserDefaults.standard.object(forKey: "hapticsOn") as? Bool ?? true
        strength = UserDefaults.standard.object(forKey: "hapticStrength") as? Double ?? 1.0
        configure()
        let center = NotificationCenter.default
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.configure() }
            }
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in try? self?.engine?.start() }
        }
    }

    var statusText: String {
        switch source {
        case .device: return "Haptics come from this device's Taptic Engine."
        case .controller(let name): return "Haptics come from your \(name)."
        case .none:
            return "This device has no Taptic Engine, so you won't feel haptics here. iPads don't have one. Connect a game controller with rumble, such as a DualSense or Xbox controller, and Rotor Pal will use it instead. On iPhone, haptics work straight away."
        }
    }

    func configure() {
        engine?.stop(completionHandler: nil)
        engine = nil
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics, let e = try? CHHapticEngine() {
            engine = e
            source = .device
        } else if let controller = GCController.controllers().first(where: { $0.haptics != nil }),
                  let e = controller.haptics?.createEngine(withLocality: .default) {
            engine = e
            source = .controller(controller.vendorName ?? "game controller")
        } else {
            source = .none
        }
        engine?.playsHapticsOnly = true
        engine?.resetHandler = { [weak self] in
            Task { @MainActor in try? self?.engine?.start() }
        }
        try? engine?.start()
    }

    // MARK: Building blocks

    private func tick(_ time: TimeInterval, _ intensity: Double, _ sharpness: Double) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(min(1, intensity * strength))),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness)),
        ], relativeTime: time)
    }

    private func buzz(_ time: TimeInterval, _ duration: TimeInterval, _ intensity: Double, _ sharpness: Double) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(min(1, intensity * strength))),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness)),
        ], relativeTime: time, duration: duration)
    }

    func play(_ events: [CHHapticEvent]) {
        guard enabled, let engine, !events.isEmpty else { return }
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try engine.start()
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Haptics are a bonus; never interrupt practice because of them.
        }
    }

    // MARK: Named patterns

    func fingerDown(count: Int) { play([tick(0, 0.35 + 0.1 * Double(min(count, 5)), 0.9)]) }

    func keyPress(isModifier: Bool) { play([tick(0, isModifier ? 0.4 : 0.7, isModifier ? 0.3 : 0.8)]) }

    func success() { play([tick(0, 0.6, 0.5), tick(0.09, 0.8, 0.8), tick(0.18, 1.0, 1.0)]) }

    func miss() { play([tick(0, 0.9, 0.1), tick(0.14, 0.7, 0.05)]) }

    func preview() { play([tick(0, 0.8, 0.6), buzz(0.08, 0.12, 0.5, 0.3)]) }

    /// A pattern that reflects the shape of a recognised gesture: one click per finger per tap,
    /// rising ramps for swipes up or right, falling ramps for down or left, a ratchet for the rotor, and so on.
    func play(gesture g: RecognizedGesture) {
        var events: [CHHapticEvent] = []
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
        play(events)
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
