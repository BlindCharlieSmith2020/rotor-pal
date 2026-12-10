// SPDX-License-Identifier: GPL-2.0-or-later
// Buttons that jump into Settings, and buttons that run the user's own shortcuts.

import RotorPalCore
import SwiftUI
import UIKit

@MainActor
final class ShortcutStore: ObservableObject {
    @Published var shortcuts: [UserShortcut] { didSet { save() } }
    private let key = "userShortcuts"

    init() {
        shortcuts = ListCodec.decode(UserShortcut.self, from: UserDefaults.standard.data(forKey: key))
    }

    private func save() { UserDefaults.standard.set(ListCodec.encode(shortcuts), forKey: key) }
}

@MainActor
enum SettingsOpener {
    /// Tries each unofficial link in turn. If none is accepted, opens Rotor Pal's own page in Settings,
    /// which is the one link Apple documents, and says how to get to the right page from there.
    static func open(_ destination: SettingsDestination, completion: @escaping (String) -> Void) {
        tryNext(destination.candidateURLs[...], destination: destination, completion: completion)
    }

    private static func tryNext(_ remaining: ArraySlice<URL>, destination: SettingsDestination, completion: @escaping (String) -> Void) {
        guard let url = remaining.first else {
            if let app = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(app) { _ in }
            }
            completion("iOS didn't accept a direct link, so Rotor Pal opened Settings instead. From there, go to \(destination.path).")
            return
        }
        UIApplication.shared.open(url, options: [:]) { accepted in
            if accepted {
                completion("Opened Settings. If you land at the top of Settings instead of the page, go to \(destination.path).")
            } else {
                tryNext(remaining.dropFirst(), destination: destination, completion: completion)
            }
        }
    }

    static func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}

struct QuickSettingsView: View {
    @EnvironmentObject private var store: ShortcutStore
    @State private var status = ""
    @State private var editing: UserShortcut?
    @State private var adding = false

    var body: some View {
        NavigationStack {
            List {
                if !status.isEmpty {
                    Section { Text(status).accessibilityLabel("Status: \(status)") }
                }
                Section {
                    ForEach(SettingsCatalog.destinations) { d in
                        Button(d.title) {
                            SettingsOpener.open(d) { message in
                                status = message
                                Announcer.shared.say(message, interrupt: false)
                            }
                        }
                        .accessibilityHint("Opens Settings. Path: \(d.path).")
                    }
                } header: { Text("Settings pages").heading() } footer: {
                    Text("Apple doesn't publish links to most Settings pages. Rotor Pal tries the unofficial ones, which on recent iOS versions often open Settings at its top level rather than the exact page. Each button tells you the path, just in case.")
                }

                Section {
                    if store.shortcuts.isEmpty {
                        Text("No shortcut buttons yet. Add one with the exact name it has in the Shortcuts app.")
                    }
                    ForEach(store.shortcuts) { s in
                        Button(s.buttonTitle) { run(s) }
                            .accessibilityHint("Runs the shortcut named \(s.name).")
                            .accessibilityActions {
                                Button("Edit") { editing = s }
                                Button("Open in Shortcuts") { if let u = ShortcutLinks.openURL(name: s.name) { UIApplication.shared.open(u) } }
                            }
                            .contextMenu {
                                Button("Edit") { editing = s }
                            }
                    }
                    .onDelete { store.shortcuts.remove(atOffsets: $0) }
                    .onMove { store.shortcuts.move(fromOffsets: $0, toOffset: $1) }
                    Button("Add a shortcut button") { adding = true }
                } header: { Text("My shortcuts").heading() } footer: {
                    Text("Running a shortcut switches to the Shortcuts app briefly, then usually comes back. Edit and Open in Shortcuts are in the actions rotor.")
                }

                Section {
                    NavigationLink("Guide: handy shortcuts to build") { ShortcutGuideView() }
                    Button("Open the Shortcuts app") { UIApplication.shared.open(ShortcutLinks.galleryURL) }
                } header: { Text("Help").heading() }
            }
            .navigationTitle("Quick")
            .toolbar { EditButton() }
            .sheet(isPresented: $adding) {
                ShortcutEditor(shortcut: UserShortcut(name: "")) { new in store.shortcuts.append(new) }
            }
            .sheet(item: $editing) { s in
                ShortcutEditor(shortcut: s) { updated in
                    if let i = store.shortcuts.firstIndex(where: { $0.id == updated.id }) { store.shortcuts[i] = updated }
                }
            }
        }
    }

    private func run(_ s: UserShortcut) {
        guard let url = ShortcutLinks.runURL(name: s.name, input: s.input) else { return }
        Haptics.shared.preview()
        UIApplication.shared.open(url) { ok in
            if !ok {
                status = "Couldn't open Shortcuts. Check the Shortcuts app is installed."
                Announcer.shared.say(status)
            }
        }
    }
}

struct ShortcutEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var shortcut: UserShortcut
    var onSave: (UserShortcut) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Shortcut name, exactly as in Shortcuts", text: $shortcut.name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Button label (optional)", text: $shortcut.label)
                    TextField("Text to send as input (optional)", text: $shortcut.input)
                } footer: {
                    Text("The name has to match exactly, including capitals and spaces.")
                }
                Section {
                    Button("Test it now") {
                        if let url = ShortcutLinks.runURL(name: shortcut.name, input: shortcut.input) { UIApplication.shared.open(url) }
                    }
                    .disabled(shortcut.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle(shortcut.name.isEmpty ? "New shortcut button" : "Edit shortcut button")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(shortcut); dismiss() }
                        .disabled(shortcut.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

struct ShortcutGuideView: View {
    private struct Recipe: Identifiable { let title: String; let steps: String; var id: String { title } }
    private let recipes: [Recipe] = [
        Recipe(title: "Finding the actions", steps: "In Shortcuts, create a new shortcut and open the action search. Type VoiceOver. Recent versions list actions such as Set VoiceOver, which can turn it on, off or toggle it, and VoiceOver options like speaking rate. Action names change between iOS versions, so if one here isn't listed, search for a word from it."),
        Recipe(title: "Toggle VoiceOver", steps: "New shortcut. Add Set VoiceOver. Change its setting to Toggle. Name it Toggle Screen Reader. Then add a button for it here using that exact name. Careful: toggling VoiceOver off leaves you without speech until you toggle it back, so also keep the triple-click Accessibility Shortcut set up."),
        Recipe(title: "Set your speech rate", steps: "New shortcut. Search the actions for speaking rate. If your version has a VoiceOver speaking rate action, add it and choose the percent you like, for example 70. Make a second one with a slower rate for reading long documents. Name them Rate Fast and Rate Slow."),
        Recipe(title: "Ask which rate", steps: "Start with Choose from Menu, with options such as Slow, Normal and Fast. Under each option, add the speaking rate action with a different value. One button here then gives you a spoken menu."),
        Recipe(title: "Speak something", steps: "Add Speak Text and set its text to Shortcut Input. In Rotor Pal, give the button some input text, and the shortcut will read it out. A handy way to hear a voice that Shortcuts can use."),
        Recipe(title: "Use a shortcut from VoiceOver itself", steps: "In Settings, Accessibility, VoiceOver, Commands, you can usually assign a gesture or keyboard command to run any shortcut. That way you don't need to open Rotor Pal at all."),
        Recipe(title: "Back Tap", steps: "On iPhone, Settings, Accessibility, Touch, Back Tap can run a shortcut when you double or triple tap the back of the phone. iPads don't have Back Tap."),
    ]

    var body: some View {
        List(recipes) { r in
            VStack(alignment: .leading, spacing: 4) {
                Text(r.title).font(.headline).heading()
                Text(r.steps)
            }
            .accessibilityElement(children: .combine)
        }
        .navigationTitle("Shortcut guide")
    }
}
