// SPDX-License-Identifier: GPL-2.0-or-later
// Settings notes: structured forms, autosaved, exported as JSON or readable text through Files.

import RotorPalCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor
final class BackupStore: ObservableObject {
    @Published var backup: SetupBackup { didSet { scheduleSave() } }
    @Published var lastError: String?
    private var saveTask: Task<Void, Never>?

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("setup.json")
    }

    init() {
        if let data = try? Data(contentsOf: Self.fileURL), let b = try? BackupCodec.decode(data) {
            backup = b
        } else {
            backup = SetupBackup(device: UIDevice.current.model, systemVersion: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled, let self else { return }
            self.saveNow()
        }
    }

    func saveNow() {
        do { try BackupCodec.encode(backup).write(to: Self.fileURL, options: .atomic) }
        catch { lastError = "Couldn't save: \(error.localizedDescription)" }
    }

    func touch() { backup.updated = Date() }
}

/// One document type for both exports, so a single file exporter can be used.
struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .plainText, .ahap, .data] }
    static var writableContentTypes: [UTType] { [.json, .plainText, .ahap, .data] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct BackupHomeView: View {
    @EnvironmentObject private var store: BackupStore
    @State private var exportDoc: ExportDocument?
    @State private var exportType: UTType = .json
    @State private var exportName = ""
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingImport: SetupBackup?
    @State private var message = ""

    private var dateText: String { store.backup.updated.formatted(date: .long, time: .shortened) }

    var body: some View {
        NavigationStack {
            Form {
                if !message.isEmpty { Section { Text(message).accessibilityLabel("Status: \(message)") } }
                Section {
                    TextField("Title", text: $store.backup.title)
                    TextField("Device", text: $store.backup.device)
                    TextField("System version", text: $store.backup.systemVersion)
                    Text("Last updated \(dateText)")
                    Button("Mark as updated now") { store.touch() }
                } header: { Text("About this record").heading() }

                Section {
                    NavigationLink("Voices and rates (\(store.backup.voices.count))") { VoicesEditor() }
                    NavigationLink("Rotor (\(store.backup.rotor.count))") { RotorEditor() }
                    NavigationLink("Verbosity and punctuation") { VerbosityEditor() }
                    NavigationLink("Activities (\(store.backup.activities.count))") { ActivitiesEditor() }
                    NavigationLink("Pronunciations (\(store.backup.pronunciations.count))") { PronunciationsEditor() }
                    NavigationLink("Braille") { BrailleEditor() }
                    NavigationLink("Other notes") {
                        Form { TextField("Anything else worth remembering", text: $store.backup.generalNotes, axis: .vertical).lineLimit(5...20) }
                            .navigationTitle("Other notes")
                    }
                } header: { Text("My setup").heading() } footer: {
                    Text("iOS doesn't let apps read VoiceOver's settings, so you record them here by hand. Everything saves automatically.")
                }

                Section {
                    Button("Export backup file (JSON)") { export(json: true) }
                    Button("Export readable summary (text)") { export(json: false) }
                    ShareLink("Share summary", item: SetupSummary.render(store.backup, dateText: dateText))
                    Button("Import backup file") { showImporter = true }
                    NavigationLink("Read the summary") {
                        ScrollView { Text(SetupSummary.render(store.backup, dateText: dateText)).padding().textSelection(.enabled) }
                            .navigationTitle("Summary")
                    }
                } header: { Text("Backup and restore").heading() } footer: {
                    Text("Save to iCloud Drive or On My iPad in Files. After a reset, import the JSON file to get your notes back, then follow the summary to set VoiceOver up again.")
                }
            }
            .navigationTitle("My Setup")
            .fileExporter(isPresented: $showExporter, document: exportDoc, contentType: exportType, defaultFilename: exportName) { result in
                switch result {
                case .success(let url): say("Saved \(url.lastPathComponent).")
                case .failure(let error): say("Export didn't work: \(error.localizedDescription)")
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url): load(url)
                case .failure(let error): say("Couldn't open that file: \(error.localizedDescription)")
                }
            }
            .confirmationDialog("Replace your current notes with the imported backup?", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }), titleVisibility: .visible) {
                Button("Replace my notes", role: .destructive) {
                    if let b = pendingImport { store.backup = b; store.saveNow(); say("Backup imported.") }
                    pendingImport = nil
                }
                Button("Cancel", role: .cancel) { pendingImport = nil }
            }
        }
    }

    private func export(json: Bool) {
        store.saveNow()
        do {
            exportDoc = ExportDocument(data: json ? try BackupCodec.encode(store.backup) : Data(SetupSummary.render(store.backup, dateText: dateText).utf8))
            exportType = json ? .json : .plainText
            exportName = BackupCodec.suggestedFileName(for: store.backup, ext: json ? "json" : "txt")
            showExporter = true
        } catch { say("Couldn't prepare the file: \(error.localizedDescription)") }
    }

    private func load(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            pendingImport = try BackupCodec.decode(data)
        } catch {
            say((error as? LocalizedError)?.errorDescription ?? "Couldn't read that file.")
        }
    }

    private func say(_ text: String) { message = text; Announcer.shared.say(text) }
}

// MARK: - Section editors

private struct PercentStepper: View {
    let title: String
    @Binding var value: Int
    var body: some View {
        Stepper(value: $value, in: 0...100, step: 5) { Text("\(title): \(value) percent") }
            .accessibilityValue("\(value) percent")
    }
}

struct VoicesEditor: View {
    @EnvironmentObject private var store: BackupStore
    @EnvironmentObject private var lab: VoiceLab

    var body: some View {
        Form {
            ForEach($store.backup.voices) { $v in
                Section {
                    TextField("Language, for example English (New Zealand)", text: $v.language)
                    TextField("Voice", text: $v.voice)
                    Menu("Pick an installed voice") {
                        ForEach(lab.voices.prefix(300)) { info in Button(info.spokenDescription) { v.voice = info.name; if v.language.isEmpty { v.language = VoiceCatalog.languageName(info.language) } } }
                    }
                    PercentStepper(title: "Rate", value: $v.ratePercent)
                    TextField("Pitch (if you changed it)", text: $v.pitch)
                    TextField("Notes", text: $v.notes, axis: .vertical)
                    Button("Delete this voice", role: .destructive) { store.backup.voices.removeAll { $0.id == v.id } }
                } header: { Text(v.language.isEmpty ? "New voice" : v.language).heading() }
            }
            Button("Add a voice") { store.backup.voices.append(LanguageVoice()) }
        }
        .navigationTitle("Voices and rates")
    }
}

struct RotorEditor: View {
    @EnvironmentObject private var store: BackupStore
    @State private var custom = ""

    var body: some View {
        List {
            Section {
                ForEach($store.backup.rotor) { $r in
                    Toggle(r.name, isOn: $r.enabled)
                        .accessibilityActions {
                            Button("Move up") { move(r.id, by: -1) }
                            Button("Move down") { move(r.id, by: 1) }
                        }
                }
                .onDelete { store.backup.rotor.remove(atOffsets: $0) }
                .onMove { store.backup.rotor.move(fromOffsets: $0, toOffset: $1) }
            } header: { Text("Your rotor, in order").heading() } footer: {
                Text("Switched on means it's ticked in VoiceOver's Rotor settings. Use Move up and Move down in the actions rotor to reorder.")
            }
            Section {
                HStack {
                    TextField("Other rotor item", text: $custom)
                    Button("Add") { add(custom); custom = "" }.disabled(custom.isEmpty)
                }
                ForEach(RotorEntry.suggestions.filter { s in !store.backup.rotor.contains { $0.name == s } }, id: \.self) { s in
                    Button("Add \(s)") { add(s) }
                }
            } header: { Text("Add items").heading() }
        }
        .navigationTitle("Rotor")
        .toolbar { EditButton() }
    }

    private func add(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        store.backup.rotor.append(RotorEntry(name: trimmed))
        Announcer.shared.say("Added \(trimmed).")
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let i = store.backup.rotor.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard store.backup.rotor.indices.contains(j) else { return }
        store.backup.rotor.swapAt(i, j)
        Announcer.shared.say("\(store.backup.rotor[j].name), position \(j + 1) of \(store.backup.rotor.count).")
    }
}

struct VerbosityEditor: View {
    @EnvironmentObject private var store: BackupStore

    private var hints: Binding<Int> {
        Binding(get: { store.backup.verbosity.speakHints.map { $0 ? 1 : 2 } ?? 0 },
                set: { store.backup.verbosity.speakHints = $0 == 0 ? nil : $0 == 1 })
    }

    var body: some View {
        Form {
            Picker("Punctuation", selection: $store.backup.verbosity.punctuation) {
                ForEach(PunctuationLevel.allCases) { Text($0.rawValue).tag($0) }
            }
            Picker("Speak hints", selection: hints) {
                Text("Not recorded").tag(0); Text("On").tag(1); Text("Off").tag(2)
            }
            TextField("Capital letters (speak cap, pitch change, sound...)", text: $store.backup.verbosity.capitalLetters)
            TextField("Deleting text", text: $store.backup.verbosity.deletingText)
            TextField("Emoji", text: $store.backup.verbosity.emoji)
            TextField("Numbers and tables", text: $store.backup.verbosity.numbersAndTables)
            TextField("Media descriptions", text: $store.backup.verbosity.mediaDescriptions)
            TextField("Other verbosity notes", text: $store.backup.verbosity.notes, axis: .vertical)
        }
        .navigationTitle("Verbosity")
    }
}

struct ActivitiesEditor: View {
    @EnvironmentObject private var store: BackupStore

    var body: some View {
        Form {
            ForEach($store.backup.activities) { $a in
                Section {
                    TextField("Activity name", text: $a.name)
                    TextField("Voice", text: $a.voice)
                    Toggle("Changes speaking rate", isOn: Binding(get: { a.ratePercent != nil }, set: { a.ratePercent = $0 ? (a.ratePercent ?? 50) : nil }))
                    if a.ratePercent != nil {
                        PercentStepper(title: "Rate", value: Binding(get: { a.ratePercent ?? 50 }, set: { a.ratePercent = $0 }))
                    }
                    Picker("Punctuation", selection: $a.punctuation) { ForEach(PunctuationLevel.allCases) { Text($0.rawValue).tag($0) } }
                    TextField("Switches on automatically in (apps or contexts)", text: $a.appliesTo)
                    TextField("Other changes", text: $a.otherChanges, axis: .vertical)
                    Button("Delete this activity", role: .destructive) { store.backup.activities.removeAll { $0.id == a.id } }
                } header: { Text(a.name.isEmpty ? "New activity" : a.name).heading() }
            }
            Button("Add an activity") { store.backup.activities.append(ActivityRecord()) }
        }
        .navigationTitle("Activities")
    }
}

struct PronunciationsEditor: View {
    @EnvironmentObject private var store: BackupStore
    @EnvironmentObject private var lab: VoiceLab

    var body: some View {
        Form {
            ForEach($store.backup.pronunciations) { $p in
                Section {
                    TextField("Phrase as written", text: $p.phrase)
                    TextField("Say it as", text: $p.substitution)
                    Toggle("Ignore case", isOn: $p.ignoreCase)
                    Text(p.voices.isEmpty ? "Applies to all voices" : "Voices: \(p.voices.joined(separator: ", "))")
                    Menu("Add a voice it applies to") {
                        ForEach(Array(Set(lab.voices.map(\.name))).sorted().prefix(300), id: \.self) { name in
                            Button(name) { if !p.voices.contains(name) { p.voices.append(name) } }
                        }
                    }
                    if !p.voices.isEmpty { Button("Clear voices (all voices)") { p.voices = [] } }
                    TextField("Languages, separated by commas", text: Binding(
                        get: { p.languages.joined(separator: ", ") },
                        set: { p.languages = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }))
                    Button("Hear it in voice A") { lab.speakA(p.substitution.isEmpty ? p.phrase : p.substitution) }
                    Button("Delete this pronunciation", role: .destructive) { store.backup.pronunciations.removeAll { $0.id == p.id } }
                } header: { Text(p.phrase.isEmpty ? "New pronunciation" : p.phrase).heading() }
            }
            Button("Add a pronunciation") { store.backup.pronunciations.append(PronunciationRecord()) }
        }
        .navigationTitle("Pronunciations")
    }
}

struct BrailleEditor: View {
    @EnvironmentObject private var store: BackupStore
    var body: some View {
        Form {
            TextField("Output (uncontracted, contracted, eight-dot)", text: $store.backup.braille.output)
            TextField("Input", text: $store.backup.braille.input)
            TextField("Braille table", text: $store.backup.braille.table)
            TextField("Displays you pair", text: $store.backup.braille.displays)
            TextField("Status cell", text: $store.backup.braille.statusCell)
            TextField("Other braille notes", text: $store.backup.braille.notes, axis: .vertical)
        }
        .navigationTitle("Braille")
    }
}
