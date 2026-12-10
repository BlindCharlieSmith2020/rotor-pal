// SPDX-License-Identifier: GPL-2.0-or-later
// Platform-neutral description of speech voices, plus saved favourite combinations.

import Foundation

public enum VoiceQualityLevel: String, Codable, CaseIterable, Comparable, Identifiable {
    case standard = "Default", enhanced = "Enhanced", premium = "Premium"
    public var id: String { rawValue }
    public static func < (a: Self, b: Self) -> Bool { allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)! }
}

public enum VoiceSource: String, Codable, CaseIterable, Identifiable {
    case system = "Built in", thirdParty = "From another app", personal = "Personal Voice", novelty = "Novelty"
    public var id: String { rawValue }
}

public struct VoiceInfo: Identifiable, Equatable, Hashable, Codable {
    public var identifier: String
    public var name: String
    public var language: String
    public var quality: VoiceQualityLevel
    public var source: VoiceSource
    public var gender: String
    public var id: String { identifier }

    public init(identifier: String, name: String, language: String, quality: VoiceQualityLevel, isPersonal: Bool = false, isNovelty: Bool = false, gender: String = "") {
        self.identifier = identifier; self.name = name; self.language = language; self.quality = quality; self.gender = gender
        if isPersonal { source = .personal }
        else if isNovelty { source = .novelty }
        else if Self.isThirdParty(identifier) { source = .thirdParty }
        else { source = .system }
    }

    /// Voices supplied by speech synthesis extensions (for example eSpeak NG or DECtalk apps) don't use Apple's identifier prefix.
    public static func isThirdParty(_ identifier: String) -> Bool { !identifier.hasPrefix("com.apple.") }

    public var spokenDescription: String {
        var parts = [name, VoiceCatalog.languageName(language)]
        if quality != .standard { parts.append(quality.rawValue) }
        if source != .system { parts.append(source.rawValue) }
        return parts.joined(separator: ", ")
    }
}

public struct VoiceFilter: Equatable {
    public var search = ""
    public var qualities: Set<VoiceQualityLevel> = Set(VoiceQualityLevel.allCases)
    public var sources: Set<VoiceSource> = Set(VoiceSource.allCases)
    public var languagePrefix = ""
    public init() {}
}

public struct VoiceGroup: Identifiable, Equatable {
    public var language: String
    public var voices: [VoiceInfo]
    public var id: String { language }
}

public enum VoiceCatalog {
    public static func languageName(_ code: String, locale: Locale = Locale(identifier: "en_NZ")) -> String {
        locale.localizedString(forIdentifier: code) ?? code
    }

    public static func filter(_ voices: [VoiceInfo], _ f: VoiceFilter) -> [VoiceInfo] {
        let q = f.search.trimmingCharacters(in: .whitespaces).lowercased()
        return voices.filter { v in
            guard f.qualities.contains(v.quality), f.sources.contains(v.source) else { return false }
            if !f.languagePrefix.isEmpty && !v.language.lowercased().hasPrefix(f.languagePrefix.lowercased()) { return false }
            if q.isEmpty { return true }
            return v.name.lowercased().contains(q) || v.language.lowercased().contains(q)
                || languageName(v.language).lowercased().contains(q) || v.identifier.lowercased().contains(q)
        }
    }

    /// Groups voices by language, preferred language first, then alphabetically by language name.
    /// Within a group: Personal Voice, third-party, then by quality (best first) and name.
    public static func grouped(_ voices: [VoiceInfo], preferredLanguage: String = "en-NZ") -> [VoiceGroup] {
        let groups = Dictionary(grouping: voices, by: \.language)
        let order: (VoiceInfo, VoiceInfo) -> Bool = { a, b in
            let rank: (VoiceInfo) -> Int = { v in v.source == .personal ? 0 : (v.source == .thirdParty ? 1 : 2) }
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            if a.quality != b.quality { return a.quality > b.quality }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
        let prefBase = preferredLanguage.split(separator: "-").first.map(String.init) ?? preferredLanguage
        return groups.keys.sorted { a, b in
            let score: (String) -> Int = { $0 == preferredLanguage ? 0 : ($0.hasPrefix(prefBase + "-") || $0 == prefBase ? 1 : 2) }
            if score(a) != score(b) { return score(a) < score(b) }
            return languageName(a) < languageName(b)
        }.map { VoiceGroup(language: $0, voices: groups[$0]!.sorted(by: order)) }
    }

    public static func counts(_ voices: [VoiceInfo]) -> String {
        let q = Dictionary(grouping: voices, by: \.quality).mapValues(\.count)
        let s = Dictionary(grouping: voices, by: \.source).mapValues(\.count)
        var parts = ["\(voices.count) voices"]
        for level in VoiceQualityLevel.allCases { if let n = q[level] { parts.append("\(n) \(level.rawValue.lowercased())") } }
        if let n = s[.thirdParty] { parts.append("\(n) from other apps") }
        if let n = s[.personal] { parts.append("\(n) Personal Voice") }
        return parts.joined(separator: ", ")
    }
}

/// Speech settings as AVSpeechUtterance understands them, with friendly conversions.
public struct SpeechParameters: Codable, Equatable {
    /// AVSpeechUtterance rate, 0 to 1. 0.5 is the system default.
    public var rate: Double
    /// Pitch multiplier, 0.5 to 2.
    public var pitch: Double
    /// Volume, 0 to 1.
    public var volume: Double

    public init(rate: Double = 0.5, pitch: Double = 1, volume: Double = 1) {
        self.rate = Self.clamp(rate, 0, 1); self.pitch = Self.clamp(pitch, 0.5, 2); self.volume = Self.clamp(volume, 0, 1)
    }

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { v.isNaN ? lo : min(max(v, lo), hi) }

    public var ratePercent: Int { Int((rate * 100).rounded()) }
    public var pitchPercent: Int { Int((pitch * 100).rounded()) }
    public var volumePercent: Int { Int((volume * 100).rounded()) }
    public var spoken: String { "rate \(ratePercent) percent, pitch \(pitchPercent) percent, volume \(volumePercent) percent" }
}

public struct VoiceFavourite: Codable, Equatable, Identifiable {
    public var id: UUID
    public var title: String
    public var voiceIdentifier: String
    public var voiceName: String
    public var parameters: SpeechParameters
    public init(id: UUID = UUID(), title: String, voiceIdentifier: String, voiceName: String, parameters: SpeechParameters) {
        self.id = id; self.title = title; self.voiceIdentifier = voiceIdentifier; self.voiceName = voiceName; self.parameters = parameters
    }
    enum CodingKeys: String, CodingKey { case id, title, voiceIdentifier, voiceName, parameters }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID()); title = c.value(.title, ""); voiceIdentifier = c.value(.voiceIdentifier, "")
        voiceName = c.value(.voiceName, ""); parameters = c.value(.parameters, SpeechParameters())
    }

    public static func defaultTitle(voiceName: String, parameters: SpeechParameters) -> String {
        "\(voiceName) at \(parameters.ratePercent) percent"
    }
}

/// Simple JSON list storage for small arrays (favourites, shortcut buttons).
public enum ListCodec {
    public static func encode<T: Encodable>(_ list: [T]) -> Data { (try? JSONEncoder().encode(list)) ?? Data("[]".utf8) }
    public static func decode<T: Decodable>(_ type: T.Type, from data: Data?) -> [T] {
        guard let data else { return [] }
        return (try? JSONDecoder().decode([T].self, from: data)) ?? []
    }
}

public enum SampleTexts {
    public static let all: [String] = [
        "Kia ora! This is how I sound. The quick brown fox jumps over the lazy dog.",
        "Heading level 2. Settings. Button. Double-tap to open. 3 of 12.",
        "On Tuesday the 14th at 3:45 pm, the temperature reached 21 degrees, and the bill came to $42.50.",
        "Punctuation check: commas, full stops. Question marks? Exclamation marks! Brackets (like these) and quotes, \"like this\".",
        "Numbers: 1, 22, 333, 4,444, 55,555. Phone 021 555 0199. Email charlie@example.com.",
    ]
}
