// SPDX-License-Identifier: GPL-2.0-or-later
// Keyboard trainer. Keys arrive two ways: UIKit presses on a first-responder view, and the
// Game Controller framework's GCKeyboard feed. Whichever sees a key first wins.

import GameController
import RotorPalCore
import SwiftUI
import UIKit

enum KeySource: String { case uikit = "app", gameController = "keyboard feed" }

/// Turns HID usage codes into Rotor Pal's key names.
enum HIDNames {
    static func name(usage: Int) -> String? {
        switch usage {
        case 4...29: return String(UnicodeScalar(UInt8(97 + usage - 4)))
        case 30...38: return String(usage - 29)
        case 39: return "0"
        case 40, 88: return "return"
        case 41: return "escape"
        case 42: return "delete"
        case 43: return "tab"
        case 44: return "space"
        case 45: return "-"
        case 46: return "="
        case 47: return "["
        case 48: return "]"
        case 49: return "\\"
        case 51: return ";"
        case 52: return "'"
        case 53: return "`"
        case 54: return ","
        case 55: return "."
        case 56: return "/"
        case 57: return "caps lock"
        case 79: return "right"
        case 80: return "left"
        case 81: return "down"
        case 82: return "up"
        case 224, 228: return "control"
        case 225, 229: return "shift"
        case 226, 230: return "option"
        case 227, 231: return "command"
        default: return nil
        }
    }

    static let modifierNames: Set<String> = ["control", "shift", "option", "command", "caps lock"]

    static func modifier(forName name: String) -> KeyModifier? {
        switch name {
        case "control": return .control
        case "shift": return .shift
        case "option": return .option
        case "command": return .command
        case "caps lock": return .capsLock
        default: return nil
        }
    }
}

final class KeyCaptureUIView: UIView {
    var onStroke: ((KeyStroke, KeySource) -> Void)?

    override var canBecomeFirstResponder: Bool { true }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { DispatchQueue.main.async { [weak self] in self?.becomeFirstResponder() } }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var handled = false
        for press in presses {
            guard let key = press.key else { continue }
            let usage = key.keyCode.rawValue
            let name = HIDNames.name(usage: usage) ?? key.charactersIgnoringModifiers.lowercased()
            var mods: Set<KeyModifier> = []
            if key.modifierFlags.contains(.control) { mods.insert(.control) }
            if key.modifierFlags.contains(.alternate) { mods.insert(.option) }
            if key.modifierFlags.contains(.command) { mods.insert(.command) }
            if key.modifierFlags.contains(.shift) { mods.insert(.shift) }
            if key.modifierFlags.contains(.alphaShift) { mods.insert(.capsLock) }
            if let selfMod = HIDNames.modifier(forName: name) { mods.remove(selfMod) }
            onStroke?(KeyStroke(key: name, modifiers: mods), .uikit)
            handled = true
        }
        if !handled { super.pressesBegan(presses, with: event) }
    }
}

struct KeyCapture: UIViewRepresentable {
    var onStroke: (KeyStroke, KeySource) -> Void
    func makeUIView(context: Context) -> KeyCaptureUIView {
        let v = KeyCaptureUIView()
        v.accessibilityElementsHidden = true
        return v
    }
    func updateUIView(_ v: KeyCaptureUIView, context: Context) { v.onStroke = onStroke }
}

/// Watches GCKeyboard. It reports physical keys, including modifiers, and is used both to show
/// whether a keyboard is connected and as a second way to see key combinations.
@MainActor
final class KeyboardWatcher: ObservableObject {
    @Published private(set) var keyboardName: String?
    private var held: Set<String> = []
    var onStroke: ((KeyStroke, KeySource) -> Void)?

    init() {
        attach(GCKeyboard.coalesced)
        NotificationCenter.default.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] note in
            let kb = note.object as? GCKeyboard
            Task { @MainActor in self?.attach(kb) }
        }
        NotificationCenter.default.addObserver(forName: .GCKeyboardDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.attach(GCKeyboard.coalesced) }
        }
    }

    private func attach(_ keyboard: GCKeyboard?) {
        keyboardName = keyboard.map { $0.vendorName ?? "Keyboard" }
        keyboard?.keyboardInput?.keyChangedHandler = { [weak self] _, _, code, pressed in
            let usage = code.rawValue
            Task { @MainActor in self?.handle(usage: usage, pressed: pressed) }
        }
    }

    private func handle(usage: Int, pressed: Bool) {
        guard let name = HIDNames.name(usage: usage) else { return }
        if !pressed { held.remove(name); return }
        held.insert(name)
        let mods = Set(held.compactMap(HIDNames.modifier(forName:)))
        if HIDNames.modifierNames.contains(name) {
            onStroke?(KeyStroke(key: name, modifiers: mods.subtracting([HIDNames.modifier(forName: name)!])), .gameController)
        } else {
            onStroke?(KeyStroke(key: name, modifiers: mods), .gameController)
        }
    }
}

struct KeyboardTrainerView: View {
    enum Mode: String, CaseIterable, Identifiable { case explore = "Explore keys", drill = "Command drill", list = "Command list"; var id: String { rawValue } }

    @StateObject private var watcher = KeyboardWatcher()
    @State private var mode: Mode = .explore
    @State private var lastHeard = "Nothing yet."
    @State private var drill: [KeyCommandLesson] = KeyboardCatalog.lessons.shuffled()
    @State private var drillIndex = 0
    @State private var drillScore = QuizScore()
    @State private var drillFeedback = ""
    @State private var lastStroke: (KeyStroke, Date)?

    private var current: KeyCommandLesson? { drill.indices.contains(drillIndex) ? drill[drillIndex] : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Mode", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            Text(watcher.keyboardName.map { "Keyboard connected: \($0)." } ?? "No hardware keyboard found. Connect your Bluetooth keyboard to practise.")
                .font(.footnote)

            switch mode {
            case .explore: exploreView
            case .drill: drillView
            case .list: listView
            }
            Spacer(minLength: 0)
        }
        .padding()
        .background(KeyCapture { stroke, source in heard(stroke, source) }.frame(width: 1, height: 1))
        .onAppear { watcher.onStroke = { stroke, source in heard(stroke, source) } }
        .navigationTitle("Keyboard trainer")
    }

    private var exploreView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Press any key or combination. Rotor Pal says what it heard and gives a little tap. Keys that VoiceOver or iPadOS take for themselves won't show up here, which is useful to know too.")
            Text("Last key: \(lastHeard)").font(.title3).accessibilityLabel("Last key: \(lastHeard)")
        }
    }

    private var drillView: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let c = current {
                Text("Command \(drillIndex + 1) of \(drill.count)").font(.subheadline).heading()
                Text("Press \(c.spokenCombo)").font(.title2.bold())
                Text(c.effect)
                if c.interceptedWhenScreenReaderOn {
                    Text(c.note ?? "VoiceOver normally takes this one, so Rotor Pal may not hear it. Press it, listen for what VoiceOver does, then choose I did it.")
                        .font(.footnote)
                }
                if !drillFeedback.isEmpty { Text(drillFeedback).font(.headline).accessibilityLabel("Result: \(drillFeedback)") }
                HStack {
                    Button("I did it") { score(true, auto: false) }.buttonStyle(.borderedProminent)
                    Button("Skip") { score(false, auto: false) }.buttonStyle(.bordered)
                    Button("Say it again") { Announcer.shared.say("Press \(c.spokenCombo). \(c.effect)") }.buttonStyle(.bordered)
                }
                Text("Score so far: \(drillScore.summary)").font(.footnote)
            } else {
                Text("Drill finished. \(drillScore.summary)").font(.title3).heading()
                Button("Go again") { drill = KeyboardCatalog.lessons.shuffled(); drillIndex = 0; drillScore = QuizScore(); drillFeedback = "" }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var listView: some View {
        List {
            Section {
                Text("VO means holding Control and Option together, or Caps Lock if you've set it as the VoiceOver key. If a command here doesn't work on your version, press VO K for VoiceOver's own keyboard help, which describes every key you press. Press Escape to leave it.")
                    .font(.footnote)
            }
            ForEach(KeyboardCatalog.lessons) { c in
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.spokenCombo).font(.headline)
                    Text(c.effect)
                    if let note = c.note { Text(note).font(.footnote).foregroundStyle(.secondary) }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .listStyle(.plain)
    }

    private func heard(_ stroke: KeyStroke, _ source: KeySource) {
        // The same press often arrives from both feeds; ignore the echo.
        if let previous = lastStroke, previous.0 == stroke, Date().timeIntervalSince(previous.1) < 0.25 { return }
        lastStroke = (stroke, Date())
        let isModifier = HIDNames.modifierNames.contains(stroke.key)
        Haptics.shared.keyPress(isModifier: isModifier)
        switch mode {
        case .explore:
            lastHeard = stroke.spoken
            if !isModifier || stroke.modifiers.isEmpty { Announcer.shared.say(stroke.spoken) }
        case .drill:
            guard !isModifier, let c = current else { return }
            if c.matches(stroke) { score(true, auto: true) }
            else {
                drillFeedback = "Rotor Pal heard \(stroke.spoken). Try \(c.spokenCombo)."
                Announcer.shared.say(drillFeedback)
            }
        case .list:
            break
        }
    }

    private func score(_ right: Bool, auto: Bool) {
        guard let c = current else { return }
        drillScore.record(right)
        if right { Haptics.shared.success() } else { Haptics.shared.miss() }
        drillFeedback = right ? (auto ? "Heard it! \(c.spokenCombo)." : "Great.") : "Skipped. It was \(c.spokenCombo)."
        drillIndex += 1
        if let next = current { Announcer.shared.say("\(drillFeedback) Next: press \(next.spokenCombo). \(next.effect)") }
        else { Announcer.shared.say("\(drillFeedback) Drill finished. \(drillScore.summary)") }
    }
}
