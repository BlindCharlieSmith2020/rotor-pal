// SPDX-License-Identifier: GPL-2.0-or-later
import RotorPalCore
import SwiftUI

struct VoiceTesterView: View {
    @EnvironmentObject private var lab: VoiceLab
    @State private var favouriteTitle = ""
    @State private var showSiriNote = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Sample text", text: $lab.sampleText, axis: .vertical).lineLimit(2...6)
                    Menu("Pick a sample") {
                        ForEach(SampleTexts.all, id: \.self) { s in Button(s) { lab.sampleText = s } }
                    }
                } header: { Text("What to say").heading() }

                VoiceSideSection(title: "Voice A", voiceID: $lab.voiceA, params: $lab.paramsA) { lab.speakA() }
                VoiceSideSection(title: "Voice B", voiceID: $lab.voiceB, params: $lab.paramsB) { lab.speakB() }

                Section {
                    Button("Play A, then B") { lab.speakAThenB() }
                    Button("Swap A and B") { lab.swap(); Announcer.shared.say("Swapped.") }
                    Button("Stop speaking") { lab.stop() }
                    if let label = lab.speakingLabel { Text("Now speaking: \(label)") }
                } header: { Text("Compare").heading() } footer: {
                    Text("With VoiceOver on, its own speech can talk over the sample. A two-finger tap after pressing Play silences VoiceOver until the next thing you touch.")
                }

                Section {
                    TextField("Favourite name (optional)", text: $favouriteTitle)
                    Button("Save voice A as a favourite") { lab.saveFavourite(fromA: true, title: favouriteTitle); favouriteTitle = "" }
                    Button("Save voice B as a favourite") { lab.saveFavourite(fromA: false, title: favouriteTitle); favouriteTitle = "" }
                    ForEach(lab.favourites) { f in
                        Button {
                            lab.speak(lab.sampleText, voice: f.voiceIdentifier, params: f.parameters, label: f.title)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(f.title)
                                Text("\(f.voiceName), \(f.parameters.spoken)\(lab.isInstalled(f) ? "" : ", not installed now")")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityHint("Plays the sample with this favourite.")
                        .accessibilityActions {
                            Button("Load into voice A") { lab.apply(f, toA: true) }
                            Button("Load into voice B") { lab.apply(f, toA: false) }
                            Button("Delete") { lab.favourites.removeAll { $0.id == f.id } }
                        }
                    }
                    .onDelete { lab.favourites.remove(atOffsets: $0) }
                } header: { Text("Favourites").heading() } footer: {
                    Text("Load and Delete are in the actions rotor on each favourite.")
                }

                Section {
                    NavigationLink("Browse all \(lab.voices.count) voices") { VoiceBrowserView(selection: nil) }
                    Text(VoiceCatalog.counts(lab.voices)).font(.footnote)
                    Text(lab.personalVoiceText)
                    if lab.personalVoiceStatus != .authorized && lab.personalVoiceStatus != .unsupported {
                        Button("Allow Personal Voice") { lab.requestPersonalVoice() }
                    }
                    Button("Refresh the voice list") { lab.reload(); Announcer.shared.say(VoiceCatalog.counts(lab.voices)) }
                } header: { Text("Installed voices").heading() }

                Section {
                    Text("Siri voices, including the new expressive ones, aren't in this list. Apple doesn't give apps access to Siri voices, and there's no permitted way around that. Apps get the downloadable system voices instead, many of which come in Enhanced and Premium versions that sound much smoother than the default ones.")
                    Button("Download more voices in Settings") {
                        if let d = SettingsCatalog.destinations.first(where: { $0.id == "spoken" }) {
                            SettingsOpener.open(d) { Announcer.shared.say($0, interrupt: false) }
                        }
                    }
                    .accessibilityHint("Path: Settings, Accessibility, Spoken Content, Voices. Pick a language, then a voice with Enhanced or Premium next to it.")
                    Text("In Settings, go to Accessibility, Spoken Content, Voices, choose a language, then download any voice marked Enhanced or Premium. VoiceOver's own Speech settings also download voices. Come back and choose Refresh the voice list.")
                        .font(.footnote)
                } header: { Text("About Siri voices").heading() }
            }
            .navigationTitle("Voices")
        }
    }
}

struct VoiceSideSection: View {
    @EnvironmentObject private var lab: VoiceLab
    let title: String
    @Binding var voiceID: String?
    @Binding var params: SpeechParameters
    var play: () -> Void

    var body: some View {
        Section {
            NavigationLink {
                VoiceBrowserView(selection: $voiceID)
            } label: {
                Text("Voice: \(lab.info(voiceID)?.spokenDescription ?? "system default")")
            }
            LabeledSlider(title: "Rate", value: $params.rate, range: 0...1, step: 0.01) { "\(Int(($0 * 100).rounded())) percent" }
            LabeledSlider(title: "Pitch", value: $params.pitch, range: 0.5...2, step: 0.05) { "\(Int(($0 * 100).rounded())) percent" }
            LabeledSlider(title: "Volume", value: $params.volume, range: 0...1, step: 0.05) { "\(Int(($0 * 100).rounded())) percent" }
            Button("Reset rate, pitch and volume") { params = SpeechParameters() }
            Button("Play \(title)") { play() }
        } header: { Text(title).heading() }
    }
}

struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let describe: (Double) -> String

    var body: some View {
        VStack(alignment: .leading) {
            Text("\(title): \(describe(value))").accessibilityHidden(true)
            Slider(value: $value, in: range, step: step) { Text(title) }
                .accessibilityLabel(title)
                .accessibilityValue(describe(value))
        }
    }
}

/// Searchable, grouped list of every voice. With a selection binding it works as a picker.
struct VoiceBrowserView: View {
    @EnvironmentObject private var lab: VoiceLab
    @Environment(\.dismiss) private var dismiss
    var selection: Binding<String?>?
    @State private var filter = VoiceFilter()

    var body: some View {
        let shown = VoiceCatalog.filter(lab.voices, filter)
        let groups = VoiceCatalog.grouped(shown, preferredLanguage: Locale.current.identifier.replacingOccurrences(of: "_", with: "-"))
        List {
            Section {
                ForEach(VoiceQualityLevel.allCases) { q in
                    Toggle("Show \(q.rawValue.lowercased()) quality", isOn: Binding(
                        get: { filter.qualities.contains(q) },
                        set: { if $0 { filter.qualities.insert(q) } else { filter.qualities.remove(q) } }))
                }
                Toggle("Only voices from other apps and Personal Voice", isOn: Binding(
                    get: { !filter.sources.contains(.system) },
                    set: { filter.sources = $0 ? [.thirdParty, .personal] : Set(VoiceSource.allCases) }))
                Text("\(shown.count) voices shown")
            } header: { Text("Filters").heading() }

            ForEach(groups) { group in
                Section {
                    ForEach(group.voices) { v in
                        Button {
                            if let selection { selection.wrappedValue = v.identifier; dismiss() } else { lab.preview(v) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(v.name)
                                    Text([v.quality.rawValue, v.source == .system ? nil : v.source.rawValue, v.gender.isEmpty ? nil : v.gender]
                                        .compactMap { $0 }.joined(separator: ", "))
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selection?.wrappedValue == v.identifier { Image(systemName: "checkmark").accessibilityHidden(true) }
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(selection?.wrappedValue == v.identifier ? .isSelected : [])
                        .accessibilityHint(selection == nil ? "Plays a sample." : "Chooses this voice.")
                        .accessibilityActions {
                            Button("Play a sample") { lab.preview(v) }
                            Button("Use as voice A") { lab.voiceA = v.identifier; Announcer.shared.say("\(v.name) is voice A.") }
                            Button("Use as voice B") { lab.voiceB = v.identifier; Announcer.shared.say("\(v.name) is voice B.") }
                        }
                    }
                } header: { Text(VoiceCatalog.languageName(group.language)).heading() }
            }
        }
        .searchable(text: $filter.search, prompt: "Search voices or languages")
        .navigationTitle(selection == nil ? "All voices" : "Choose a voice")
    }
}
