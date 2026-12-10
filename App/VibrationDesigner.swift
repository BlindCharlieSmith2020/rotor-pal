// SPDX-License-Identifier: GPL-2.0-or-later
// Vibration designer: record a rhythm by tapping and holding a pad, edit it, save it, assign it to
// Rotor Pal's own events, and export or import AHAP files through Files.

import RotorPalCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension UTType {
    /// AHAP files are JSON. Imported files are accepted as JSON or plain data too, then checked.
    static let ahap = UTType(filenameExtension: "ahap", conformingTo: .json) ?? .json
}

// MARK: - Library store helpers

@MainActor
extension Haptics {
    func addPattern(_ p: HapticPattern) { library.patterns.append(p) }

    func updatePattern(_ p: HapticPattern) {
        if let i = library.patterns.firstIndex(where: { $0.id == p.id }) { library.patterns[i] = p }
    }

    func deletePattern(_ p: HapticPattern) {
        guard !p.builtIn else { return }
        library.patterns.removeAll { $0.id == p.id }
        for cue in HapticCue.allCases where library.settings[cue].patternID == p.id { library.settings[cue].patternID = nil }
    }

    func duplicate(_ p: HapticPattern) -> HapticPattern {
        let copy = HapticPattern(name: p.name + " copy", events: p.events)
        library.patterns.append(copy)
        return copy
    }
}

// MARK: - Recording pad

final class RhythmPadView: UIView {
    var onDown: ((TimeInterval) -> Void)?
    var onUp: ((TimeInterval) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = false
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 16
        layer.borderWidth = 2
        layer.borderColor = UIColor.tintColor.cgColor
        isAccessibilityElement = true
        accessibilityTraits = [.allowsDirectInteraction]
        accessibilityDirectTouchOptions = [.silentOnTouch]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { if let t = touches.first { onDown?(t.timestamp) } }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { if let t = touches.first { onUp?(t.timestamp) } }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { if let t = touches.first { onUp?(t.timestamp) } }
}

struct RhythmPad: UIViewRepresentable {
    var label: String
    var hint: String
    var onDown: (TimeInterval) -> Void
    var onUp: (TimeInterval) -> Void

    func makeUIView(context: Context) -> RhythmPadView {
        let v = RhythmPadView()
        v.onDown = onDown
        v.onUp = onUp
        return v
    }

    func updateUIView(_ v: RhythmPadView, context: Context) {
        v.onDown = onDown
        v.onUp = onUp
        v.accessibilityLabel = label
        v.accessibilityHint = hint
    }
}

// MARK: - Designer home

struct VibrationDesignerView: View {
    @EnvironmentObject private var haptics: Haptics
    @State private var exportDoc: ExportDocument?
    @State private var exportName = ""
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var message = ""
    @State private var editing: HapticPattern?

    var body: some View {
        List {
            if !message.isEmpty { Section { Text(message).accessibilityLabel("Status: \(message)") } }
            Section {
                NavigationLink("Record a new vibration") { RecordVibrationView() }
                Button("Import an AHAP file") { showImporter = true }
            } header: { Text("Make a vibration").heading() } footer: {
                Text("Like the Create New Vibration screen for ringtones, but for Rotor Pal's own haptics. Apps can't change VoiceOver's own system haptics, or the vibrations iOS uses for calls and alerts.")
            }

            Section {
                ForEach(haptics.library.patterns) { p in
                    Button { editing = p } label: {
                        VStack(alignment: .leading) {
                            Text(p.name)
                            Text((p.builtIn ? "Built in, " : "") + p.summary).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Opens this pattern to edit it.")
                    .accessibilityActions {
                        Button("Play") { haptics.play(pattern: p) }
                        Button("Duplicate") { _ = haptics.duplicate(p) }
                        Button("Export as AHAP") { export(p) }
                        if !p.builtIn { Button("Delete") { haptics.deletePattern(p) } }
                    }
                }
            } header: { Text("My patterns").heading() } footer: {
                Text("Play, Duplicate, Export and Delete are in the actions rotor.")
            }

            Section {
                NavigationLink("Assign patterns to Rotor Pal events") { CueAssignmentView() }
                NavigationLink("Controller and haptic settings") { HapticSettingsView() }
            } header: { Text("Use your patterns").heading() }
        }
        .navigationTitle("Vibration designer")
        .sheet(item: $editing) { p in PatternEditorView(pattern: p) }
        .fileExporter(isPresented: $showExporter, document: exportDoc, contentType: .ahap, defaultFilename: exportName) { result in
            switch result {
            case .success(let url): say("Saved \(url.lastPathComponent).")
            case .failure(let error): say("Export didn't work: \(error.localizedDescription)")
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.ahap, .json, .data]) { result in
            switch result {
            case .success(let url): importFile(url)
            case .failure(let error): say("Couldn't open that file: \(error.localizedDescription)")
            }
        }
    }

    private func export(_ p: HapticPattern) {
        do {
            exportDoc = ExportDocument(data: try AHAP.encode(p))
            exportName = AHAP.fileName(for: p)
            showExporter = true
        } catch { say("Couldn't prepare the file.") }
    }

    private func importFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            var p = try AHAP.decode(data, fallbackName: url.deletingPathExtension().lastPathComponent)
            p.id = UUID()
            haptics.addPattern(p)
            say("Imported \(p.name), \(p.summary).")
        } catch {
            say((error as? LocalizedError)?.errorDescription ?? "Couldn't read that file.")
        }
    }

    private func say(_ text: String) { message = text; Announcer.shared.say(text) }
}

// MARK: - Recording

struct RecordVibrationView: View {
    @EnvironmentObject private var haptics: Haptics
    @State private var recorder = RhythmRecorder()
    @State private var events: [HapticEventSpec] = []
    @State private var recording = false
    @State private var name = ""
    @State private var intensity = 1.0
    @State private var sharpness = 0.6

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Choose Start recording, then tap and hold on the pad to tap out your rhythm. Short touches become taps, and holds become buzzes of the same length. Choose Stop recording when you're done.")
                HStack {
                    Button(recording ? "Stop recording" : "Start recording") { recording ? stop() : start() }
                        .buttonStyle(.borderedProminent)
                    Button("Play") { playDraft() }.disabled(events.isEmpty || recording)
                }
                Text(recording ? "Recording. Touches so far: \(recorder.touchCount)." : (events.isEmpty ? "Nothing recorded yet." : "Recorded: \(draft.summary)."))
                    .accessibilityAddTraits(.updatesFrequently)

                RhythmPad(label: recording ? "Recording pad, recording" : "Recording pad",
                          hint: recording ? "Tap and hold to add to your rhythm." : "Choose Start recording first.") { t in
                    guard recording else { Announcer.shared.say("Choose Start recording first."); return }
                    recorder.touchDown(at: t)
                    haptics.test(pattern: HapticPattern(name: "", events: [HapticEventSpec(time: 0, intensity: intensity, sharpness: sharpness)]),
                                 controller: .both, device: true)
                } onUp: { t in
                    guard recording else { return }
                    recorder.touchUp(at: t)
                }
                .frame(maxWidth: .infinity, minHeight: 260)

                LabeledSlider(title: "Intensity", value: $intensity, range: 0...1, step: 0.05) { "\(Int(($0 * 100).rounded())) percent" }
                LabeledSlider(title: "Sharpness", value: $sharpness, range: 0...1, step: 0.05) { "\(Int(($0 * 100).rounded())) percent" }
                TextField("Name for this vibration", text: $name)
                    .textFieldStyle(.roundedBorder)
                Button("Save to my patterns") { save() }.disabled(events.isEmpty || recording)
            }
            .padding()
        }
        .navigationTitle("Record a vibration")
    }

    private var draft: HapticPattern { HapticPattern(name: name.isEmpty ? "My vibration" : name, events: events) }

    private func start() {
        recorder.begin(at: ProcessInfo.processInfo.systemUptime)
        recording = true
        events = []
        Announcer.shared.say("Recording. Tap the pad.")
    }

    private func stop() {
        events = recorder.finish(at: ProcessInfo.processInfo.systemUptime, intensity: intensity, sharpness: sharpness)
        recording = false
        Announcer.shared.say(events.isEmpty ? "Stopped. Nothing was recorded." : "Stopped. Recorded \(draft.summary).")
    }

    private func playDraft() {
        var p = draft
        p.events = events.map { e in var e = e; e.intensity = intensity; e.sharpness = sharpness; return e }
        haptics.play(pattern: p)
    }

    private func save() {
        var p = draft
        p.events = events.map { e in var e = e; e.intensity = intensity; e.sharpness = sharpness; return e }
        haptics.addPattern(p)
        Announcer.shared.say("Saved \(p.name).")
        events = []
        name = ""
    }
}

// MARK: - Editing

struct PatternEditorView: View {
    @EnvironmentObject private var haptics: Haptics
    @Environment(\.dismiss) private var dismiss
    @State var pattern: HapticPattern

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if pattern.builtIn {
                        Text("\(pattern.name), built in. Duplicate it to change it.")
                    } else {
                        TextField("Name", text: $pattern.name)
                    }
                    Text(pattern.summary)
                    Button("Play") { haptics.play(pattern: pattern) }
                    if pattern.builtIn {
                        Button("Duplicate to edit") {
                            pattern = haptics.duplicate(pattern)
                        }
                    }
                } header: { Text("Pattern").heading() }

                if !pattern.builtIn {
                    Section {
                        ForEach($pattern.events) { $e in
                            VStack(alignment: .leading) {
                                Text(String(format: "%@ at %.2f seconds", e.kind == .transient ? "Tap" : "Buzz", e.time)).heading()
                                Stepper(value: $e.time, in: 0...30, step: 0.05) { Text(String(format: "Time: %.2f seconds", e.time)) }
                                if e.kind == .continuous {
                                    Stepper(value: $e.duration, in: 0.05...5, step: 0.05) { Text(String(format: "Length: %.2f seconds", e.duration)) }
                                }
                                LabeledSlider(title: "Intensity", value: $e.intensity, range: 0...1, step: 0.05) { "\(Int(($0 * 100).rounded())) percent" }
                                LabeledSlider(title: "Sharpness", value: $e.sharpness, range: 0...1, step: 0.05) { "\(Int(($0 * 100).rounded())) percent" }
                                Picker("Type", selection: $e.kind) {
                                    Text("Tap").tag(HapticEventKind.transient)
                                    Text("Buzz").tag(HapticEventKind.continuous)
                                }
                                .pickerStyle(.segmented)
                                Button("Delete this vibration", role: .destructive) { pattern.events.removeAll { $0.id == e.id } }
                            }
                        }
                        Button("Add a tap at the end") {
                            pattern.events.append(HapticEventSpec(time: pattern.duration + 0.2))
                        }
                        Button("Add a buzz at the end") {
                            pattern.events.append(HapticEventSpec(time: pattern.duration + 0.2, kind: .continuous, duration: 0.3))
                        }
                    } header: { Text("Vibrations in this pattern").heading() }
                }
            }
            .navigationTitle(pattern.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if !pattern.builtIn { haptics.updatePattern(pattern) }
                        dismiss()
                    }
                }
            }
        }
    }
}
