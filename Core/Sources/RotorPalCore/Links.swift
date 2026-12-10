// SPDX-License-Identifier: GPL-2.0-or-later
// Links into Settings and Shortcuts.

import Foundation

public struct UserShortcut: Codable, Equatable, Identifiable {
    public var id: UUID
    /// The exact name of the shortcut in the Shortcuts app.
    public var name: String
    /// Optional label for the button. The shortcut name is used when empty.
    public var label: String
    /// Optional text passed to the shortcut as input.
    public var input: String
    public init(id: UUID = UUID(), name: String, label: String = "", input: String = "") { self.id = id; self.name = name; self.label = label; self.input = input }
    public var buttonTitle: String { label.trimmingCharacters(in: .whitespaces).isEmpty ? name : label }

    enum CodingKeys: String, CodingKey { case id, name, label, input }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID()); name = c.value(.name, ""); label = c.value(.label, ""); input = c.value(.input, "")
    }
}

public enum ShortcutLinks {
    /// shortcuts://run-shortcut?name=... with optional text input.
    public static func runURL(name: String, input: String = "") -> URL? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var c = URLComponents()
        c.scheme = "shortcuts"
        c.host = "run-shortcut"
        var items = [URLQueryItem(name: "name", value: trimmed)]
        if !input.isEmpty {
            items.append(URLQueryItem(name: "input", value: "text"))
            items.append(URLQueryItem(name: "text", value: input))
        }
        c.queryItems = items
        // URLComponents leaves "+" and "&"-like characters that Shortcuts may misread; encode them strictly.
        c.percentEncodedQuery = items.map { "\($0.name)=\(strictEncode($0.value ?? ""))" }.joined(separator: "&")
        return c.url
    }

    public static func openURL(name: String) -> URL? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return URL(string: "shortcuts://open-shortcut?name=\(strictEncode(trimmed))")
    }

    public static let galleryURL = URL(string: "shortcuts://")!
    public static let createURL = URL(string: "shortcuts://create-shortcut")!

    static func strictEncode(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}

/// A Settings page Rotor Pal tries to open. iOS has no public, documented link to most
/// Settings pages, so every destination lists the unofficial links to try and a spoken path as a fallback.
public struct SettingsDestination: Identifiable, Equatable {
    public var id: String
    public var title: String
    /// Unofficial links tried in order. They may open the page, open Settings at its top level, or do nothing.
    public var candidates: [String]
    /// How to get there by hand.
    public var path: String

    public init(id: String, title: String, candidates: [String], path: String) { self.id = id; self.title = title; self.candidates = candidates; self.path = path }

    public var candidateURLs: [URL] { candidates.compactMap(URL.init(string:)) }
}

public enum SettingsCatalog {
    public static let destinations: [SettingsDestination] = [
        SettingsDestination(id: "accessibility", title: "Accessibility",
                            candidates: ["App-prefs:ACCESSIBILITY", "App-prefs:root=ACCESSIBILITY"],
                            path: "Settings, Accessibility"),
        SettingsDestination(id: "voiceover", title: "VoiceOver settings",
                            candidates: ["App-prefs:ACCESSIBILITY&path=VOICEOVER_TITLE", "App-prefs:root=ACCESSIBILITY&path=VOICEOVER_TITLE"],
                            path: "Settings, Accessibility, VoiceOver"),
        SettingsDestination(id: "speech", title: "VoiceOver speech and voices",
                            candidates: ["App-prefs:ACCESSIBILITY&path=VOICEOVER_TITLE/Speech", "App-prefs:ACCESSIBILITY&path=VOICEOVER_TITLE"],
                            path: "Settings, Accessibility, VoiceOver, Speech"),
        SettingsDestination(id: "spoken", title: "Spoken Content (download voices)",
                            candidates: ["App-prefs:ACCESSIBILITY&path=SPEECH_TITLE", "App-prefs:ACCESSIBILITY"],
                            path: "Settings, Accessibility, Spoken Content, Voices"),
        SettingsDestination(id: "personalvoice", title: "Personal Voice",
                            candidates: ["App-prefs:ACCESSIBILITY&path=PERSONAL_VOICE", "App-prefs:ACCESSIBILITY"],
                            path: "Settings, Accessibility, Personal Voice"),
        SettingsDestination(id: "shortcut", title: "Accessibility Shortcut (triple-click)",
                            candidates: ["App-prefs:ACCESSIBILITY&path=ACCESSIBILITY_SHORTCUT", "App-prefs:ACCESSIBILITY"],
                            path: "Settings, Accessibility, Accessibility Shortcut"),
        SettingsDestination(id: "keyboards", title: "Keyboards and hardware keyboard",
                            candidates: ["App-prefs:General&path=Keyboard", "App-prefs:General"],
                            path: "Settings, General, Keyboard, Hardware Keyboard"),
        SettingsDestination(id: "bluetooth", title: "Bluetooth",
                            candidates: ["App-prefs:Bluetooth", "App-prefs:root=Bluetooth"],
                            path: "Settings, Bluetooth"),
        SettingsDestination(id: "siri", title: "Siri voice",
                            candidates: ["App-prefs:SIRI", "App-prefs:root=SIRI"],
                            path: "Settings, Siri, Voice"),
    ]
}
