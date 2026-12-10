// SPDX-License-Identifier: GPL-2.0-or-later
// A hand-recorded copy of someone's screen reader setup, saved as JSON and as plain text.
// Decoding is forgiving: missing fields fall back to defaults, so older and newer files both load.

import Foundation

extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

public enum PunctuationLevel: String, Codable, CaseIterable, Identifiable {
    case unset = "Not recorded", none = "None", some = "Some", all = "All", custom = "Custom"
    public var id: String { rawValue }
}

public struct LanguageVoice: Codable, Equatable, Identifiable {
    public var id: UUID
    public var language: String
    public var voice: String
    /// Speaking rate as the percent shown in Settings, 0 to 100.
    public var ratePercent: Int
    public var pitch: String
    public var notes: String
    public init(id: UUID = UUID(), language: String = "", voice: String = "", ratePercent: Int = 50, pitch: String = "", notes: String = "") {
        self.id = id; self.language = language; self.voice = voice; self.ratePercent = ratePercent; self.pitch = pitch; self.notes = notes
    }
    enum CodingKeys: String, CodingKey { case id, language, voice, ratePercent, pitch, notes }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID()); language = c.value(.language, ""); voice = c.value(.voice, "")
        ratePercent = c.value(.ratePercent, 50); pitch = c.value(.pitch, ""); notes = c.value(.notes, "")
    }
}

public struct RotorEntry: Codable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var enabled: Bool
    public init(id: UUID = UUID(), name: String = "", enabled: Bool = true) { self.id = id; self.name = name; self.enabled = enabled }
    enum CodingKeys: String, CodingKey { case id, name, enabled }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID()); name = c.value(.name, ""); enabled = c.value(.enabled, true)
    }

    /// Common rotor options, offered as a starting list.
    public static let suggestions = ["Characters", "Words", "Lines", "Speaking Rate", "Volume", "Containers", "Headings", "Links",
                                     "Form Controls", "Actions", "Edit", "Text Selection", "Punctuation", "Typing Mode",
                                     "Hints", "Language", "Voices", "Vertical Navigation", "Audio Ducking", "Braille Screen Input",
                                     "Handwriting", "Zoom", "Live Recognition", "Activities"]
}

public struct VerbositySettings: Codable, Equatable {
    public var punctuation: PunctuationLevel
    public var speakHints: Bool?
    public var capitalLetters: String
    public var deletingText: String
    public var emoji: String
    public var numbersAndTables: String
    public var mediaDescriptions: String
    public var notes: String
    public init(punctuation: PunctuationLevel = .unset, speakHints: Bool? = nil, capitalLetters: String = "", deletingText: String = "",
                emoji: String = "", numbersAndTables: String = "", mediaDescriptions: String = "", notes: String = "") {
        self.punctuation = punctuation; self.speakHints = speakHints; self.capitalLetters = capitalLetters; self.deletingText = deletingText
        self.emoji = emoji; self.numbersAndTables = numbersAndTables; self.mediaDescriptions = mediaDescriptions; self.notes = notes
    }
    enum CodingKeys: String, CodingKey { case punctuation, speakHints, capitalLetters, deletingText, emoji, numbersAndTables, mediaDescriptions, notes }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        punctuation = c.value(.punctuation, .unset); speakHints = c.value(.speakHints, nil as Bool?)
        capitalLetters = c.value(.capitalLetters, ""); deletingText = c.value(.deletingText, ""); emoji = c.value(.emoji, "")
        numbersAndTables = c.value(.numbersAndTables, ""); mediaDescriptions = c.value(.mediaDescriptions, ""); notes = c.value(.notes, "")
    }
}

public struct ActivityRecord: Codable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var voice: String
    public var ratePercent: Int?
    public var punctuation: PunctuationLevel
    /// Apps or contexts that switch this activity on automatically.
    public var appliesTo: String
    public var otherChanges: String
    public init(id: UUID = UUID(), name: String = "", voice: String = "", ratePercent: Int? = nil, punctuation: PunctuationLevel = .unset, appliesTo: String = "", otherChanges: String = "") {
        self.id = id; self.name = name; self.voice = voice; self.ratePercent = ratePercent; self.punctuation = punctuation; self.appliesTo = appliesTo; self.otherChanges = otherChanges
    }
    enum CodingKeys: String, CodingKey { case id, name, voice, ratePercent, punctuation, appliesTo, otherChanges }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID()); name = c.value(.name, ""); voice = c.value(.voice, ""); ratePercent = c.value(.ratePercent, nil as Int?)
        punctuation = c.value(.punctuation, .unset); appliesTo = c.value(.appliesTo, ""); otherChanges = c.value(.otherChanges, "")
    }
}

public struct PronunciationRecord: Codable, Equatable, Identifiable {
    public var id: UUID
    public var phrase: String
    public var substitution: String
    /// Which voices the rule applies to. Empty means all voices.
    public var voices: [String]
    public var languages: [String]
    public var ignoreCase: Bool
    public init(id: UUID = UUID(), phrase: String = "", substitution: String = "", voices: [String] = [], languages: [String] = [], ignoreCase: Bool = true) {
        self.id = id; self.phrase = phrase; self.substitution = substitution; self.voices = voices; self.languages = languages; self.ignoreCase = ignoreCase
    }
    enum CodingKeys: String, CodingKey { case id, phrase, substitution, voices, languages, ignoreCase }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID()); phrase = c.value(.phrase, ""); substitution = c.value(.substitution, "")
        voices = c.value(.voices, []); languages = c.value(.languages, []); ignoreCase = c.value(.ignoreCase, true)
    }
}

public struct BrailleSettings: Codable, Equatable {
    public var output: String
    public var input: String
    public var table: String
    public var displays: String
    public var statusCell: String
    public var notes: String
    public init(output: String = "", input: String = "", table: String = "", displays: String = "", statusCell: String = "", notes: String = "") {
        self.output = output; self.input = input; self.table = table; self.displays = displays; self.statusCell = statusCell; self.notes = notes
    }
    enum CodingKeys: String, CodingKey { case output, input, table, displays, statusCell, notes }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        output = c.value(.output, ""); input = c.value(.input, ""); table = c.value(.table, "")
        displays = c.value(.displays, ""); statusCell = c.value(.statusCell, ""); notes = c.value(.notes, "")
    }
}

public struct SetupBackup: Codable, Equatable {
    public static let currentSchema = 1
    public var schema: Int
    public var title: String
    public var device: String
    public var systemVersion: String
    public var updated: Date
    public var voices: [LanguageVoice]
    public var rotor: [RotorEntry]
    public var verbosity: VerbositySettings
    public var activities: [ActivityRecord]
    public var pronunciations: [PronunciationRecord]
    public var braille: BrailleSettings
    public var generalNotes: String

    public init(title: String = "My screen reader setup", device: String = "", systemVersion: String = "", updated: Date = Date(),
                voices: [LanguageVoice] = [], rotor: [RotorEntry] = [], verbosity: VerbositySettings = VerbositySettings(),
                activities: [ActivityRecord] = [], pronunciations: [PronunciationRecord] = [], braille: BrailleSettings = BrailleSettings(), generalNotes: String = "") {
        schema = Self.currentSchema
        self.title = title; self.device = device; self.systemVersion = systemVersion; self.updated = updated; self.voices = voices; self.rotor = rotor
        self.verbosity = verbosity; self.activities = activities; self.pronunciations = pronunciations; self.braille = braille; self.generalNotes = generalNotes
    }

    enum CodingKeys: String, CodingKey { case schema, title, device, systemVersion, updated, voices, rotor, verbosity, activities, pronunciations, braille, generalNotes }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        schema = c.value(.schema, Self.currentSchema); title = c.value(.title, "My screen reader setup")
        device = c.value(.device, ""); systemVersion = c.value(.systemVersion, ""); updated = c.value(.updated, Date())
        voices = c.value(.voices, []); rotor = c.value(.rotor, []); verbosity = c.value(.verbosity, VerbositySettings())
        activities = c.value(.activities, []); pronunciations = c.value(.pronunciations, []); braille = c.value(.braille, BrailleSettings())
        generalNotes = c.value(.generalNotes, "")
    }

    public var isEmpty: Bool {
        voices.isEmpty && rotor.isEmpty && activities.isEmpty && pronunciations.isEmpty && verbosity == VerbositySettings()
            && braille == BrailleSettings() && generalNotes.isEmpty
    }
}

public enum BackupError: Error, LocalizedError, Equatable {
    case notABackup
    case newerSchema(Int)
    public var errorDescription: String? {
        switch self {
        case .notABackup: return "That file isn't a Rotor Pal backup. Pick a .json file that Rotor Pal exported."
        case .newerSchema(let v): return "That backup was made by a newer Rotor Pal (format \(v)). Update Rotor Pal, then try again."
        }
    }
}

public enum BackupCodec {
    public static func encode(_ backup: SetupBackup) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return try e.encode(backup)
    }

    public static func decode(_ data: Data) throws -> SetupBackup {
        guard let object = try? JSONSerialization.jsonObject(with: data), let dict = object as? [String: Any] else { throw BackupError.notABackup }
        let known: Set<String> = ["schema", "voices", "rotor", "verbosity", "activities", "pronunciations", "braille"]
        guard !known.isDisjoint(with: dict.keys) else { throw BackupError.notABackup }
        if let schema = dict["schema"] as? Int, schema > SetupBackup.currentSchema { throw BackupError.newerSchema(schema) }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode(SetupBackup.self, from: data)
    }

    public static func suggestedFileName(for backup: SetupBackup, ext: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return "RotorPal-Setup-\(f.string(from: backup.updated)).\(ext)"
    }
}

/// Turns a backup into readable plain text with restore steps.
public enum SetupSummary {
    public static func render(_ b: SetupBackup, dateText: String? = nil) -> String {
        var out: [String] = []
        func line(_ s: String = "") { out.append(s) }
        func field(_ label: String, _ value: String) { if !value.trimmingCharacters(in: .whitespaces).isEmpty { line("\(label): \(value)") } }

        line(b.title)
        line(String(repeating: "=", count: max(3, b.title.count)))
        field("Device", b.device)
        field("System version", b.systemVersion)
        field("Last updated", dateText ?? ISO8601DateFormatter().string(from: b.updated))
        line("To restore: open Settings, then Accessibility, then VoiceOver, and work down each section below.")
        line()

        line("Speech: voices and rates")
        line("------------------------")
        if b.voices.isEmpty { line("Nothing recorded.") }
        for (i, v) in b.voices.enumerated() {
            var s = "\(i + 1). \(v.language.isEmpty ? "Language not given" : v.language): \(v.voice.isEmpty ? "voice not given" : v.voice), rate \(v.ratePercent) percent"
            if !v.pitch.isEmpty { s += ", pitch \(v.pitch)" }
            line(s)
            if !v.notes.isEmpty { line("   Note: \(v.notes)") }
        }
        line("Where: Settings, Accessibility, VoiceOver, Speech.")
        line()

        line("Rotor, in order")
        line("---------------")
        if b.rotor.isEmpty { line("Nothing recorded.") }
        for (i, r) in b.rotor.enumerated() { line("\(i + 1). \(r.name)\(r.enabled ? "" : " (turned off)")") }
        if !b.rotor.isEmpty { line("Where: Settings, Accessibility, VoiceOver, Rotor. Tick the items that are on and drag them into this order.") }
        line()

        line("Verbosity")
        line("---------")
        let v = b.verbosity
        field("Punctuation", v.punctuation == .unset ? "" : v.punctuation.rawValue)
        if let hints = v.speakHints { line("Speak hints: \(hints ? "on" : "off")") }
        field("Capital letters", v.capitalLetters)
        field("Deleting text", v.deletingText)
        field("Emoji", v.emoji)
        field("Numbers and tables", v.numbersAndTables)
        field("Media descriptions", v.mediaDescriptions)
        field("Notes", v.notes)
        if v == VerbositySettings() { line("Nothing recorded.") }
        line()

        line("Activities")
        line("----------")
        if b.activities.isEmpty { line("Nothing recorded.") }
        for a in b.activities {
            line("- \(a.name.isEmpty ? "Unnamed activity" : a.name)")
            if !a.voice.isEmpty { line("   Voice: \(a.voice)") }
            if let r = a.ratePercent { line("   Rate: \(r) percent") }
            if a.punctuation != .unset { line("   Punctuation: \(a.punctuation.rawValue)") }
            if !a.appliesTo.isEmpty { line("   Switches on in: \(a.appliesTo)") }
            if !a.otherChanges.isEmpty { line("   Other changes: \(a.otherChanges)") }
        }
        line()

        line("Pronunciations")
        line("--------------")
        if b.pronunciations.isEmpty { line("Nothing recorded.") }
        for p in b.pronunciations {
            var s = "- \"\(p.phrase)\" is said as \"\(p.substitution)\""
            s += p.voices.isEmpty ? ", all voices" : ", voices: \(p.voices.joined(separator: ", "))"
            if !p.languages.isEmpty { s += ", languages: \(p.languages.joined(separator: ", "))" }
            if !p.ignoreCase { s += ", match case" }
            line(s)
        }
        if !b.pronunciations.isEmpty { line("Where: Settings, Accessibility, VoiceOver, Speech, Pronunciations.") }
        line()

        line("Braille")
        line("-------")
        let br = b.braille
        field("Output", br.output); field("Input", br.input); field("Table", br.table)
        field("Displays", br.displays); field("Status cell", br.statusCell); field("Notes", br.notes)
        if br == BrailleSettings() { line("Nothing recorded.") }

        if !b.generalNotes.isEmpty {
            line()
            line("Other notes")
            line("-----------")
            line(b.generalNotes)
        }
        return out.joined(separator: "\n") + "\n"
    }
}
