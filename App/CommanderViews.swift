// SPDX-License-Identifier: GPL-2.0-or-later
// Screens for the Trackpad Commander and Game Controller Commander, plus guides.

import RotorPalCore
import SwiftUI

struct CommanderHomeView: View {
    @ObservedObject private var commander = Commander.shared

    var body: some View {
        List {
            Section {
                Toggle("Trainer mode: name each gesture instead of running it", isOn: $commander.trainerMode)
                Text("Last gesture: \(commander.lastInput)").accessibilityLabel("Last gesture: \(commander.lastInput)")
            } header: { Text("Trainer").heading() } footer: {
                Text("With trainer mode on, use your trackpad or controller anywhere in Rotor Pal and it tells you what it noticed.")
            }

            Section {
                Toggle("Trackpad Commander", isOn: $commander.settings.trackpadEnabled)
                ForEach(CommanderInput.trackpadInputs) { input in
                    NavigationLink { MappingEditor(input: input) } label: { MappingRow(input: input) }
                }
            } header: { Text("Trackpad gestures").heading() }

            Section {
                Toggle("Game Controller Commander", isOn: $commander.settings.controllerEnabled)
                    .onChange(of: commander.settings.controllerEnabled) { _, _ in commander.refreshControllers() }
                Text(commander.controllerNames.isEmpty ? "No game controller connected." : "Connected: \(commander.controllerNames.joined(separator: ", ")).")
                ForEach(CommanderInput.controllerInputs) { input in
                    NavigationLink { MappingEditor(input: input) } label: { MappingRow(input: input) }
                }
                Button("Restore the default controller buttons") {
                    for i in CommanderInput.controllerInputs { commander.settings[i] = CommanderSettings.defaultMappings[i] ?? CommanderAction() }
                    Announcer.shared.say("Default controller buttons restored.")
                }
            } header: { Text("Game controller buttons").heading() } footer: {
                Text("Defaults: D-pad and left stick move between items, Cross activates, Circle goes back, and the shoulder buttons switch tabs.")
            }

            Section {
                NavigationLink("Guide: trackpads and VoiceOver") { TrackpadGuideView() }
                NavigationLink("Guide: game controllers and the whole system") { ControllerGuideView() }
            } header: { Text("Guides").heading() }
        }
        .navigationTitle("Commanders")
    }
}

struct MappingRow: View {
    @ObservedObject private var commander = Commander.shared
    @EnvironmentObject private var haptics: Haptics
    @EnvironmentObject private var shortcuts: ShortcutStore
    let input: CommanderInput

    var body: some View {
        VStack(alignment: .leading) {
            Text(input.rawValue)
            Text(describe(commander.settings[input])).font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func describe(_ a: CommanderAction) -> String {
        switch a.kind {
        case .runShortcut:
            return "Run shortcut: " + (shortcuts.shortcuts.first { $0.id == a.shortcutID }?.buttonTitle ?? "none chosen")
        case .playHaptic:
            return "Play haptic: " + (haptics.library.pattern(a.patternID)?.name ?? "none chosen")
        default:
            return a.kind.rawValue
        }
    }
}

struct MappingEditor: View {
    @ObservedObject private var commander = Commander.shared
    @EnvironmentObject private var haptics: Haptics
    @EnvironmentObject private var shortcuts: ShortcutStore
    let input: CommanderInput

    private var action: Binding<CommanderAction> {
        Binding(get: { commander.settings[input] }, set: { commander.settings[input] = $0 })
    }

    var body: some View {
        Form {
            Picker("Action", selection: action.kind) {
                ForEach(CommanderActionKind.allCases) { k in Text(k.rawValue).tag(k) }
            }
            .pickerStyle(.inline)

            if commander.settings[input].kind == .runShortcut {
                if shortcuts.shortcuts.isEmpty {
                    Text("Add shortcut buttons in the Quick tab first.")
                }
                Picker("Shortcut", selection: action.shortcutID) {
                    Text("None").tag(nil as UUID?)
                    ForEach(shortcuts.shortcuts) { s in Text(s.buttonTitle).tag(s.id as UUID?) }
                }
            }
            if commander.settings[input].kind == .playHaptic {
                Picker("Haptic pattern", selection: action.patternID) {
                    Text("None").tag(nil as UUID?)
                    ForEach(haptics.library.patterns) { p in Text(p.name).tag(p.id as UUID?) }
                }
            }
            Button("Try this action") { commander.perform(commander.settings[input], source: input) }
        }
        .navigationTitle(input.rawValue)
    }
}

private struct GuidePoint: Identifiable { let title: String; let body: String; var id: String { title } }

private struct GuideList: View {
    let intro: String
    let points: [GuidePoint]
    var body: some View {
        List {
            Section { Text(intro) }
            ForEach(points) { p in
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.title).font(.headline).heading()
                    Text(p.body)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct TrackpadGuideView: View {
    var body: some View {
        GuideList(intro: "What Apple documents about trackpads and VoiceOver on iPad, and what Rotor Pal's Trackpad Commander can do.", points: [
            GuidePoint(title: "VoiceOver's pointer settings",
                       body: "In Settings, Accessibility, VoiceOver, under Pointer Control, you can set the Pointer to ignore, follow, or move the VoiceOver cursor. Speak Under Pointer lets you set a delay before the item under the pointer is spoken."),
            GuidePoint(title: "No Trackpad Commander on iPad",
                       body: "macOS VoiceOver has a Trackpad Commander, where trackpad gestures run VoiceOver commands. Apple's iPad guide doesn't describe anything like it for iPadOS. Rotor Pal's Trackpad Commander only works inside Rotor Pal."),
            GuidePoint(title: "Custom VoiceOver commands",
                       body: "VoiceOver's Commands settings let you add touch gestures and keyboard shortcuts to VoiceOver commands. Apple doesn't list trackpad gestures there."),
            GuidePoint(title: "General iPad trackpad gestures",
                       body: "Without VoiceOver, iPad trackpads support two-finger scrolling, pinch to zoom, three-finger swipes for Home and switching apps, and two-finger secondary click. VoiceOver may change how some of these behave."),
            GuidePoint(title: "Rotor Pal can't remap VoiceOver",
                       body: "Rotor Pal can't change what a trackpad does for VoiceOver or in other apps. Its mappings only run inside Rotor Pal."),
            GuidePoint(title: "What Rotor Pal detects",
                       body: "Inside Rotor Pal: trackpad clicks, secondary clicks, two-finger scrolls in four directions, pinch open and closed, and rotating. Hovering is noticed by the system but isn't mapped. If a gesture isn't named in trainer mode, iPadOS may be handling it before Rotor Pal sees it."),
        ])
        .navigationTitle("Trackpads and VoiceOver")
    }
}

struct ControllerGuideView: View {
    var body: some View {
        GuideList(intro: "A third-party app can't control other apps or the system. These are the built-in Apple features that can use a game controller, and what Rotor Pal does inside itself.", points: [
            GuidePoint(title: "Inside Rotor Pal",
                       body: "By default the D-pad or left stick moves between items, Cross activates, Circle goes back, and L1 and R1 switch tabs. You can change these mappings. Moving between items moves the VoiceOver cursor when VoiceOver is on."),
            GuidePoint(title: "Switch Control",
                       body: "Apple says you can use an adaptive accessory, joystick, game controller or MFi device as a switch. Connect it, then go to Settings, Accessibility, Switch Control, Switches, Add New Switch, External, and assign an action such as Select Item or Move to Next Item. Then turn on Switch Control. Switch Control scans items and works across the whole system. When it's on, you can't use normal touch gestures to leave it, so add it to the Accessibility Shortcut, the triple-click, first."),
            GuidePoint(title: "AssistiveTouch pointer",
                       body: "Apple lists game controllers among the pointer devices AssistiveTouch can use, alongside trackpads and mice. In Settings, Accessibility, Touch, AssistiveTouch, under Pointer Devices, choose Devices to pair one and customise its buttons. Turn on AssistiveTouch to see the pointer. Buttons can be given actions such as single tap, Home, or opening the AssistiveTouch menu."),
            GuidePoint(title: "Full Keyboard Access",
                       body: "Full Keyboard Access controls the system with a hardware keyboard. Apple doesn't document game controllers as keyboards for it, so don't count on a controller working there."),
            GuidePoint(title: "Controller button settings",
                       body: "For many controllers, Settings, General, Game Controller lets you change button assignments and profiles. That's for games and apps that use the controller."),
        ])
        .navigationTitle("Controllers and the system")
    }
}
