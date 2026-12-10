// SPDX-License-Identifier: GPL-2.0-or-later
// Haptic output settings and assigning saved patterns to Rotor Pal's events.

import RotorPalCore
import SwiftUI

struct HapticSettingsView: View {
    @EnvironmentObject private var haptics: Haptics
    @State private var speech = Announcer.shared.enabled

    var body: some View {
        Form {
            Section {
                Text(haptics.statusText)
                Toggle("Haptics", isOn: Binding(get: { haptics.settings.enabled }, set: { haptics.settings.enabled = $0 }))
                LabeledSlider(title: "Overall intensity", value: Binding(get: { haptics.settings.overallIntensity }, set: { haptics.settings.overallIntensity = $0 }),
                              range: 0.1...1, step: 0.05) { "\(Int(($0 * 100).rounded())) percent" }
                Toggle("Play on this device's Taptic Engine", isOn: Binding(get: { haptics.settings.useDevice }, set: { haptics.settings.useDevice = $0 }))
                    .disabled(!haptics.deviceHasHaptics)
                Toggle("Play on a connected game controller", isOn: Binding(get: { haptics.settings.useController }, set: { haptics.settings.useController = $0 }))
                Text("Both can be on together, so an iPhone can play on its Taptic Engine and on your controller at the same time.")
                    .font(.footnote)
                Button("Look again for a game controller") { haptics.configure(); Announcer.shared.say(haptics.statusText) }
            } header: { Text("Outputs").heading() }

            Section {
                ForEach(HapticCue.allCases) { cue in
                    NavigationLink(cue.title) { CueDetailView(cue: cue) }
                }
            } header: { Text("Each event").heading() } footer: {
                Text("Set the intensity, sharpness and controller motor for each event, and choose a saved pattern to use instead of Rotor Pal's built-in shape.")
            }

            NavigationLink("Vibration designer") { VibrationDesignerView() }

            Section {
                Toggle("Speak feedback", isOn: $speech)
                    .onChange(of: speech) { _, value in Announcer.shared.enabled = value }
                Text("With VoiceOver on, feedback is spoken by VoiceOver itself, in your own voice and rate.")
                    .font(.footnote)
            } header: { Text("Speech").heading() }

            Section {
                Text("These settings only change Rotor Pal's haptics. Apps can't change VoiceOver's own haptics or iOS system vibrations.")
            }
        }
        .navigationTitle("Haptics")
    }
}

struct CueAssignmentView: View {
    @EnvironmentObject private var haptics: Haptics

    var body: some View {
        List {
            ForEach(HapticCue.allCases) { cue in
                NavigationLink {
                    CueDetailView(cue: cue)
                } label: {
                    VStack(alignment: .leading) {
                        Text(cue.title)
                        Text(patternName(for: cue)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .navigationTitle("Assign patterns")
    }

    private func patternName(for cue: HapticCue) -> String {
        haptics.library.pattern(haptics.settings[cue].patternID).map { "Uses \($0.name)" } ?? "Uses Rotor Pal's built-in shape"
    }
}

struct CueDetailView: View {
    @EnvironmentObject private var haptics: Haptics
    let cue: HapticCue

    private var cueBinding: Binding<CueSettings> {
        Binding(get: { haptics.settings[cue] }, set: { haptics.settings[cue] = $0 })
    }

    var body: some View {
        Form {
            Section {
                Picker("Pattern", selection: cueBinding.patternID) {
                    Text("Rotor Pal's built-in shape").tag(nil as UUID?)
                    ForEach(haptics.library.patterns) { p in Text(p.name).tag(p.id as UUID?) }
                }
                LabeledSlider(title: "Intensity", value: cueBinding.intensity, range: 0...1, step: 0.05) { "\(Int(($0 * 100).rounded())) percent" }
                LabeledSlider(title: "Sharpness", value: cueBinding.sharpness, range: 0...1, step: 0.05) { "\(Int(($0 * 100).rounded())) percent" }
                Picker("Controller motor", selection: cueBinding.motor) {
                    ForEach(ControllerMotor.allCases) { m in Text(m.title).tag(m) }
                }
                Text("On a DualSense, the left handle motor feels heavier and the right feels sharper. The iPhone's Taptic Engine is a single actuator, so the motor choice doesn't change it.")
                    .font(.footnote)
            } header: { Text(cue.title).heading() }

            Section {
                Button("Test") { test() }
                Button("Reset this event") { haptics.settings[cue] = CueSettings(); Announcer.shared.say("Reset.") }
            }
        }
        .navigationTitle(cue.title)
    }

    private func test() {
        // Use a representative built-in shape when no saved pattern is assigned.
        var events: [HapticEventSpec]
        switch cue {
        case .success: events = BuiltInPatterns.all[0].events
        case .miss: events = BuiltInPatterns.all[1].events
        case .swipes: events = BuiltInPatterns.all[4].events
        case .rotor: events = (0..<6).map { HapticEventSpec(time: Double($0) * 0.05, intensity: 0.5 + Double($0) * 0.08, sharpness: 1) }
        default: events = [HapticEventSpec(time: 0, intensity: 0.8, sharpness: 0.8)]
        }
        haptics.play(cue: cue, events: events, ignoreEnabled: true)
    }
}
