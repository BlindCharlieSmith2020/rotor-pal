// SPDX-License-Identifier: GPL-2.0-or-later
// Lists every voice the speech synthesiser exposes and speaks samples with them.

import AVFoundation
import RotorPalCore
import SwiftUI

@MainActor
final class VoiceLab: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var voices: [VoiceInfo] = []
    @Published private(set) var personalVoiceStatus: AVSpeechSynthesizer.PersonalVoiceAuthorizationStatus = .notDetermined
    @Published var voiceA: String? { didSet { UserDefaults.standard.set(voiceA, forKey: "voiceA") } }
    @Published var voiceB: String? { didSet { UserDefaults.standard.set(voiceB, forKey: "voiceB") } }
    @Published var paramsA = SpeechParameters() { didSet { store(paramsA, "paramsA") } }
    @Published var paramsB = SpeechParameters() { didSet { store(paramsB, "paramsB") } }
    @Published var sampleText = SampleTexts.all[0]
    @Published var favourites: [VoiceFavourite] = [] { didSet { UserDefaults.standard.set(ListCodec.encode(favourites), forKey: "favourites") } }
    @Published private(set) var speakingLabel: String?

    private let synthesizer = AVSpeechSynthesizer()
    private var avVoices: [String: AVSpeechSynthesisVoice] = [:]
    private var labels: [ObjectIdentifier: String] = [:]

    override init() {
        super.init()
        synthesizer.delegate = self
        synthesizer.usesApplicationAudioSession = true
        voiceA = UserDefaults.standard.string(forKey: "voiceA")
        voiceB = UserDefaults.standard.string(forKey: "voiceB")
        paramsA = load("paramsA")
        paramsB = load("paramsB")
        favourites = ListCodec.decode(VoiceFavourite.self, from: UserDefaults.standard.data(forKey: "favourites"))
        personalVoiceStatus = AVSpeechSynthesizer.personalVoiceAuthorizationStatus
        reload()
        NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
    }

    private func store(_ p: SpeechParameters, _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(p), forKey: key)
    }

    private func load(_ key: String) -> SpeechParameters {
        guard let data = UserDefaults.standard.data(forKey: key), let p = try? JSONDecoder().decode(SpeechParameters.self, from: data) else { return SpeechParameters() }
        return p
    }

    /// Every voice from speechVoices(), whatever its quality: default, enhanced, premium, Personal Voice
    /// (once allowed) and voices supplied by other apps' speech extensions.
    func reload() {
        let all = AVSpeechSynthesisVoice.speechVoices()
        avVoices = Dictionary(all.map { ($0.identifier, $0) }, uniquingKeysWith: { a, _ in a })
        voices = all.map { v in
            let quality: VoiceQualityLevel
            switch v.quality {
            case .enhanced: quality = .enhanced
            case .premium: quality = .premium
            default: quality = .standard
            }
            let gender: String
            switch v.gender {
            case .male: gender = "male"
            case .female: gender = "female"
            default: gender = ""
            }
            return VoiceInfo(identifier: v.identifier, name: v.name, language: v.language, quality: quality,
                             isPersonal: v.voiceTraits.contains(.isPersonalVoice), isNovelty: v.voiceTraits.contains(.isNoveltyVoice), gender: gender)
        }
        if voiceA == nil || avVoices[voiceA!] == nil { voiceA = AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())?.identifier }
        if voiceB == nil || avVoices[voiceB!] == nil { voiceB = voiceA }
    }

    func requestPersonalVoice() {
        AVSpeechSynthesizer.requestPersonalVoiceAuthorization { [weak self] status in
            Task { @MainActor in
                self?.personalVoiceStatus = status
                self?.reload()
                let text: String
                switch status {
                case .authorized: text = "Personal Voice allowed. Your Personal Voices are now in the list."
                case .denied: text = "Personal Voice wasn't allowed. You can change this in Settings, Accessibility, Personal Voice."
                case .unsupported: text = "This device doesn't support Personal Voice."
                default: text = "Personal Voice permission wasn't decided."
                }
                Announcer.shared.say(text)
            }
        }
    }

    var personalVoiceText: String {
        switch personalVoiceStatus {
        case .authorized: return "Personal Voice: allowed"
        case .denied: return "Personal Voice: not allowed. Change it in Settings, Accessibility, Personal Voice, Allow Apps to Request to Use."
        case .unsupported: return "Personal Voice: not supported on this device"
        default: return "Personal Voice: not asked yet"
        }
    }

    func info(_ id: String?) -> VoiceInfo? { id.flatMap { i in voices.first { $0.identifier == i } } }

    // MARK: Speaking

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    func speak(_ text: String, voice id: String?, params: SpeechParameters, label: String, interrupt: Bool = true) {
        configureSession()
        if interrupt { synthesizer.stopSpeaking(at: .immediate) }
        let u = AVSpeechUtterance(string: text)
        if let id, let v = avVoices[id] { u.voice = v }
        u.rate = Float(params.rate)
        u.pitchMultiplier = Float(params.pitch)
        u.volume = Float(params.volume)
        u.prefersAssistiveTechnologySettings = false
        u.preUtteranceDelay = interrupt ? 0 : 0.4
        labels[ObjectIdentifier(u)] = label
        synthesizer.speak(u)
    }

    func speakA(_ text: String? = nil) { speak(text ?? sampleText, voice: voiceA, params: paramsA, label: "A") }
    func speakB(_ text: String? = nil) { speak(text ?? sampleText, voice: voiceB, params: paramsB, label: "B") }

    func speakAThenB() {
        speak(sampleText, voice: voiceA, params: paramsA, label: "A")
        speak(sampleText, voice: voiceB, params: paramsB, label: "B", interrupt: false)
    }

    func preview(_ info: VoiceInfo) {
        speak("This is \(info.name). \(sampleText)", voice: info.identifier, params: paramsA, label: info.name)
    }

    func stop() { synthesizer.stopSpeaking(at: .immediate) }

    func swap() {
        (voiceA, voiceB) = (voiceB, voiceA)
        (paramsA, paramsB) = (paramsB, paramsA)
    }

    func saveFavourite(fromA: Bool, title: String?) {
        guard let id = fromA ? voiceA : voiceB, let v = info(id) else { return }
        let p = fromA ? paramsA : paramsB
        let name = (title?.isEmpty == false) ? title! : VoiceFavourite.defaultTitle(voiceName: v.name, parameters: p)
        favourites.append(VoiceFavourite(title: name, voiceIdentifier: id, voiceName: v.name, parameters: p))
        Announcer.shared.say("Saved favourite \(name).")
    }

    func apply(_ f: VoiceFavourite, toA: Bool) {
        if toA { voiceA = f.voiceIdentifier; paramsA = f.parameters } else { voiceB = f.voiceIdentifier; paramsB = f.parameters }
    }

    func isInstalled(_ f: VoiceFavourite) -> Bool { avVoices[f.voiceIdentifier] != nil }

    // MARK: Delegate

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let key = ObjectIdentifier(utterance)
        Task { @MainActor in self.speakingLabel = self.labels[key] }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let key = ObjectIdentifier(utterance)
        Task { @MainActor in self.labels[key] = nil; if self.labels.isEmpty { self.speakingLabel = nil } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let key = ObjectIdentifier(utterance)
        Task { @MainActor in self.labels[key] = nil; if self.labels.isEmpty { self.speakingLabel = nil } }
    }
}
