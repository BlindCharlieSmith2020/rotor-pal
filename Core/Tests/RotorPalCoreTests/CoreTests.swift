// SPDX-License-Identifier: GPL-2.0-or-later
import XCTest
@testable import RotorPalCore

final class GestureTests: XCTestCase {
    func track(_ pts: [(Double, Double, Double)]) -> FingerTrack { FingerTrack(points: pts.map { TouchPoint(x: $0.0, y: $0.1, time: $0.2) }) }
    func group(_ tracks: [FingerTrack], h: Double = 800) -> ContactGroup { ContactGroup(fingers: tracks, areaHeight: h) }
    func tapGroup(fingers: Int, at t: Double, y: Double = 400) -> ContactGroup {
        group((0..<fingers).map { i in track([(100 + Double(i) * 60, y, t), (101 + Double(i) * 60, y, t + 0.08)]) })
    }

    func testSingleTapFlushesAfterWindow() {
        var acc = GestureAccumulator()
        XCTAssertEqual(acc.feed(tapGroup(fingers: 1, at: 0)), [])
        XCTAssertNil(acc.flush(now: 0.2))
        let g = acc.flush(now: 0.5)
        XCTAssertEqual(g?.kind, .tap); XCTAssertEqual(g?.taps, 1); XCTAssertEqual(g?.spokenName, "One-finger tap")
    }

    func testThreeFingerTripleTap() {
        var acc = GestureAccumulator()
        _ = acc.feed(tapGroup(fingers: 3, at: 0))
        _ = acc.feed(tapGroup(fingers: 3, at: 0.2))
        _ = acc.feed(tapGroup(fingers: 3, at: 0.4))
        let g = acc.flush(now: 1)!
        XCTAssertEqual(g.spokenName, "Three-finger triple-tap")
        XCTAssertEqual(GestureCatalog.lesson(matching: g)?.id, "ttap3")
    }

    func testDifferentFingerCountsDoNotCombine() {
        var acc = GestureAccumulator()
        _ = acc.feed(tapGroup(fingers: 1, at: 0))
        let out = acc.feed(tapGroup(fingers: 2, at: 0.15))
        XCTAssertEqual(out.first?.fingers, 1)
        XCTAssertEqual(acc.flush(now: 1)?.fingers, 2)
    }

    func testFourFingerTapEdges() {
        var acc = GestureAccumulator()
        _ = acc.feed(tapGroup(fingers: 4, at: 0, y: 50))
        let top = acc.flush(now: 1)!
        XCTAssertEqual(top.edge, .top)
        XCTAssertEqual(GestureCatalog.lesson(matching: top)?.id, "tap4top")
        _ = acc.feed(tapGroup(fingers: 4, at: 2, y: 780))
        XCTAssertEqual(GestureCatalog.lesson(matching: acc.flush(now: 3)!)?.id, "tap4bot")
    }

    func testSwipes() {
        var acc = GestureAccumulator()
        let right = acc.feed(group([track([(100, 400, 0), (150, 405, 0.05), (220, 402, 0.12)])]))
        XCTAssertEqual(right, [RecognizedGesture(kind: .swipe, fingers: 1, direction: .right)])
        let up3 = acc.feed(group((0..<3).map { i in track([(100 + Double(i) * 50, 500, 1), (100 + Double(i) * 50, 380, 1.15)]) }))
        XCTAssertEqual(up3.first?.spokenName, "Three-finger swipe up")
        XCTAssertEqual(GestureCatalog.lesson(matching: up3[0])?.id, "swu3")
    }

    func testDoubleTapAndHold() {
        var acc = GestureAccumulator()
        _ = acc.feed(tapGroup(fingers: 1, at: 0))
        let held = acc.feed(group([track([(100, 400, 0.2), (101, 401, 1.2)])]))
        XCTAssertEqual(held.first?.kind, .tapAndHold)
        XCTAssertEqual(held.first?.spokenName, "One-finger double-tap and hold")
        XCTAssertEqual(GestureCatalog.lesson(matching: held[0])?.id, "dth1")
        XCTAssertFalse(acc.hasPending)
    }

    func testHoldAlone() {
        var acc = GestureAccumulator()
        XCTAssertEqual(acc.feed(group([track([(100, 400, 0), (101, 401, 0.9)])])).first?.kind, .hold)
    }

    func testRotate() {
        // Fingers start side by side and end one above the other: 90 degrees clockwise on screen.
        let a = track([(100, 400, 0), (150, 350, 0.3)])
        let b = track([(200, 400, 0), (150, 450, 0.3)])
        let shape = ContactClassifier.classify(group([a, b]))
        XCTAssertEqual(shape, .rotate(clockwise: true))
        let a2 = track([(100, 400, 0), (150, 450, 0.3)])
        let b2 = track([(200, 400, 0), (150, 350, 0.3)])
        XCTAssertEqual(ContactClassifier.classify(group([a2, b2])), .rotate(clockwise: false))
    }

    func testScrub() {
        func zig(_ x0: Double) -> FingerTrack {
            track([(x0, 400, 0), (x0 + 60, 405, 0.1), (x0, 410, 0.2), (x0 + 60, 415, 0.3), (x0, 420, 0.4)])
        }
        XCTAssertEqual(ContactClassifier.classify(group([zig(100), zig(160)])), .scrub)
    }

    func testSplitTap() {
        let anchor = track([(100, 400, 0), (102, 401, 0.8)])
        let tapper = track([(300, 300, 0.4), (301, 300, 0.5)])
        var acc = GestureAccumulator()
        XCTAssertEqual(acc.feed(group([anchor, tapper])).first?.kind, .splitTap)
    }

    func testPinch() {
        let a = track([(100, 400, 0), (180, 400, 0.3)])
        let b = track([(300, 400, 0), (220, 400, 0.3)])
        XCTAssertEqual(ContactClassifier.classify(group([a, b])), .pinch(closing: true))
    }

    func testDragIsSlow() {
        XCTAssertEqual(ContactClassifier.classify(group([track([(100, 400, 0), (200, 500, 1.5)])])), .drag(fingers: 1))
    }
}

final class LessonTests: XCTestCase {
    func testLessonsUniqueAndMatchThemselves() {
        let ids = GestureCatalog.lessons.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(Set(GestureCatalog.lessons.map(\.name)).count, ids.count)
        for lesson in GestureCatalog.lessons {
            XCTAssertEqual(GestureCatalog.lesson(matching: lesson.target)?.id, lesson.id, lesson.id)
        }
        for c in LessonCategory.allCases { XCTAssertFalse(GestureCatalog.lessons(in: c).isEmpty) }
    }

    func testKeyMatchingAcceptsEitherVOModifier() {
        let next = KeyboardCatalog.lessons.first { $0.id == "next" }!
        XCTAssertEqual(next.spokenCombo, "VO Right Arrow")
        XCTAssertTrue(next.matches(KeyStroke(key: "right", modifiers: [.control, .option])))
        XCTAssertTrue(next.matches(KeyStroke(key: "Right", modifiers: [.capsLock])))
        XCTAssertFalse(next.matches(KeyStroke(key: "right", modifiers: [.control])))
        XCTAssertFalse(next.matches(KeyStroke(key: "right", modifiers: [.control, .option, .shift])))
        let rotor = KeyboardCatalog.lessons.first { $0.id == "rotornext" }!
        XCTAssertEqual(rotor.spokenCombo, "VO Command Right Arrow")
        XCTAssertTrue(rotor.matches(KeyStroke(key: "right", modifiers: [.control, .option, .command])))
        let notif = KeyboardCatalog.lessons.first { $0.id == "notif" }!
        XCTAssertEqual(notif.spokenCombo, "Fn VO Up Arrow")
        let tab = KeyboardCatalog.lessons.first { $0.id == "tab" }!
        XCTAssertTrue(tab.matches(KeyStroke(key: "tab", modifiers: [])))
        XCTAssertFalse(tab.interceptedWhenScreenReaderOn)
        XCTAssertTrue(KeyboardCatalog.lessons.first { $0.id == "magic" }!.interceptedWhenScreenReaderOn)
        XCTAssertEqual(KeyStroke(key: "s", modifiers: [.shift, .control]).spoken, "Control Shift S")
    }

    func testQuizIsDeterministicAndValid() {
        let a = QuizBuilder.build(count: 10, seed: 42)
        let b = QuizBuilder.build(count: 10, seed: 42)
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.count, 10)
        for q in a {
            if q.style == .perform { XCTAssertTrue(q.choices.isEmpty); continue }
            XCTAssertEqual(q.choices.count, 4)
            XCTAssertTrue(q.choices.indices.contains(q.answerIndex))
            XCTAssertEqual(Set(q.choices).count, 4)
        }
        XCTAssertEqual(QuizBuilder.build(count: 100, seed: 1).count, GestureCatalog.lessons.count)
        XCTAssertTrue(QuizBuilder.build(count: 20, seed: 3, includePerform: false).allSatisfy { $0.style != .perform })
        var s = QuizScore(); s.record(true); s.record(false); s.record(true)
        XCTAssertEqual(s.summary, "2 out of 3, 67 percent.")
    }
}

final class BackupTests: XCTestCase {
    func sample() -> SetupBackup {
        SetupBackup(title: "Charlie's iPad", device: "iPad Air M3", systemVersion: "iPadOS 27",
                    updated: Date(timeIntervalSince1970: 1_800_000_000),
                    voices: [LanguageVoice(language: "English (NZ)", voice: "eSpeak NG Charlie", ratePercent: 72, pitch: "", notes: "Main voice")],
                    rotor: [RotorEntry(name: "Headings"), RotorEntry(name: "Zoom", enabled: false)],
                    verbosity: VerbositySettings(punctuation: .some, speakHints: false),
                    activities: [ActivityRecord(name: "Coding", voice: "DECtalk Paul", ratePercent: 80, punctuation: .all, appliesTo: "Textastic")],
                    pronunciations: [PronunciationRecord(phrase: "Whangarei", substitution: "Fahng ah ray", voices: ["DECtalk Paul"])],
                    braille: BrailleSettings(output: "Contracted", table: "UEB"),
                    generalNotes: "Typing feedback: characters and words.")
    }

    func testRoundTrip() throws {
        let b = sample()
        let data = try BackupCodec.encode(b)
        XCTAssertEqual(try BackupCodec.decode(data), b)
    }

    func testForgivingDecode() throws {
        let json = #"{"schema":1,"rotor":[{"name":"Links"}],"verbosity":{"punctuation":"All"},"futureField":true}"#
        let b = try BackupCodec.decode(Data(json.utf8))
        XCTAssertEqual(b.rotor.first?.name, "Links")
        XCTAssertEqual(b.rotor.first?.enabled, true)
        XCTAssertEqual(b.verbosity.punctuation, .all)
        XCTAssertNil(b.verbosity.speakHints)
        XCTAssertTrue(b.voices.isEmpty)
    }

    func testRejectsOtherFiles() {
        XCTAssertThrowsError(try BackupCodec.decode(Data("hello".utf8))) { XCTAssertEqual($0 as? BackupError, .notABackup) }
        XCTAssertThrowsError(try BackupCodec.decode(Data(#"{"name":"x"}"#.utf8))) { XCTAssertEqual($0 as? BackupError, .notABackup) }
        XCTAssertThrowsError(try BackupCodec.decode(Data(#"{"schema":9,"rotor":[]}"#.utf8))) { XCTAssertEqual($0 as? BackupError, .newerSchema(9)) }
    }

    func testSummary() {
        let text = SetupSummary.render(sample(), dateText: "1 Jan")
        XCTAssertTrue(text.contains("1. English (NZ): eSpeak NG Charlie, rate 72 percent"))
        XCTAssertTrue(text.contains("2. Zoom (turned off)"))
        XCTAssertTrue(text.contains("Punctuation: Some"))
        XCTAssertTrue(text.contains("Speak hints: off"))
        XCTAssertTrue(text.contains("\"Whangarei\" is said as \"Fahng ah ray\", voices: DECtalk Paul"))
        XCTAssertTrue(text.contains("Switches on in: Textastic"))
        XCTAssertTrue(text.contains("Table: UEB"))
        let empty = SetupSummary.render(SetupBackup(), dateText: "x")
        XCTAssertTrue(empty.contains("Nothing recorded."))
        XCTAssertTrue(SetupBackup().isEmpty)
        XCTAssertEqual(BackupCodec.suggestedFileName(for: sample(), ext: "json").hasPrefix("RotorPal-Setup-2027-01-15"), true)
    }
}

final class LinkTests: XCTestCase {
    func testShortcutURL() {
        XCTAssertEqual(ShortcutLinks.runURL(name: " Toggle VoiceOver ")?.absoluteString, "shortcuts://run-shortcut?name=Toggle%20VoiceOver")
        XCTAssertEqual(ShortcutLinks.runURL(name: "Rate & pitch+1")?.absoluteString, "shortcuts://run-shortcut?name=Rate%20%26%20pitch%2B1")
        XCTAssertEqual(ShortcutLinks.runURL(name: "Say", input: "kia ora")?.absoluteString, "shortcuts://run-shortcut?name=Say&input=text&text=kia%20ora")
        XCTAssertNil(ShortcutLinks.runURL(name: "   "))
        XCTAssertEqual(ShortcutLinks.runURL(name: "Māori")?.absoluteString, "shortcuts://run-shortcut?name=M%C4%81ori")
        XCTAssertEqual(UserShortcut(name: "Speak rate up").buttonTitle, "Speak rate up")
    }

    func testSettingsCandidatesParse() {
        for d in SettingsCatalog.destinations {
            XCTAssertEqual(d.candidateURLs.count, d.candidates.count, d.id)
            XCTAssertFalse(d.path.isEmpty)
        }
    }
}

final class VoiceTests: XCTestCase {
    let voices = [
        VoiceInfo(identifier: "com.apple.voice.compact.en-NZ.Default", name: "Kiwi Compact", language: "en-NZ", quality: .standard),
        VoiceInfo(identifier: "com.apple.voice.premium.en-AU.Lee", name: "Lee", language: "en-AU", quality: .premium),
        VoiceInfo(identifier: "nz.charlie.espeak.en", name: "eSpeak NG Charlie", language: "en-NZ", quality: .standard),
        VoiceInfo(identifier: "com.apple.speech.personalvoice.abc", name: "Charlie", language: "en-NZ", quality: .premium, isPersonal: true),
        VoiceInfo(identifier: "com.apple.speech.synthesis.voice.Bells", name: "Bells", language: "en-US", quality: .standard, isNovelty: true),
        VoiceInfo(identifier: "com.apple.voice.enhanced.fr-FR.Thomas", name: "Thomas", language: "fr-FR", quality: .enhanced),
    ]

    func testSources() {
        XCTAssertEqual(voices[2].source, .thirdParty)
        XCTAssertEqual(voices[3].source, .personal)
        XCTAssertEqual(voices[4].source, .novelty)
        XCTAssertEqual(voices[1].source, .system)
    }

    func testGroupingOrder() {
        let g = VoiceCatalog.grouped(voices, preferredLanguage: "en-NZ")
        XCTAssertEqual(g.first?.language, "en-NZ")
        XCTAssertEqual(g.first?.voices.map(\.name), ["Charlie", "eSpeak NG Charlie", "Kiwi Compact"])
        XCTAssertEqual(g.last?.language, "fr-FR")
    }

    func testFilter() {
        var f = VoiceFilter()
        f.qualities = [.premium, .enhanced]
        XCTAssertEqual(Set(VoiceCatalog.filter(voices, f).map(\.name)), ["Lee", "Charlie", "Thomas"])
        f = VoiceFilter(); f.search = "espeak"
        XCTAssertEqual(VoiceCatalog.filter(voices, f).map(\.name), ["eSpeak NG Charlie"])
        f = VoiceFilter(); f.sources = [.thirdParty]
        XCTAssertEqual(VoiceCatalog.filter(voices, f).count, 1)
        XCTAssertTrue(VoiceCatalog.counts(voices).hasPrefix("6 voices"))
    }

    func testParametersClampAndFavourites() {
        let p = SpeechParameters(rate: 1.4, pitch: 0.1, volume: .nan)
        XCTAssertEqual(p.rate, 1); XCTAssertEqual(p.pitch, 0.5); XCTAssertEqual(p.volume, 0)
        let fav = VoiceFavourite(title: "Fast eSpeak", voiceIdentifier: "x", voiceName: "eSpeak", parameters: SpeechParameters(rate: 0.72))
        let data = ListCodec.encode([fav])
        XCTAssertEqual(ListCodec.decode(VoiceFavourite.self, from: data), [fav])
        XCTAssertEqual(ListCodec.decode(VoiceFavourite.self, from: Data("junk".utf8)), [])
        XCTAssertEqual(VoiceFavourite.defaultTitle(voiceName: "Lee", parameters: SpeechParameters(rate: 0.55)), "Lee at 55 percent")
    }
}

final class HapticLibraryTests: XCTestCase {
    func testRecorderTurnsTapsAndHoldsIntoEvents() {
        var rec = RhythmRecorder()
        rec.begin(at: 10)
        rec.touchDown(at: 10.0); rec.touchUp(at: 10.05)
        rec.touchDown(at: 10.5); rec.touchUp(at: 11.0)
        let events = rec.finish(at: 11.2)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events[0].kind, .transient)
        XCTAssertEqual(events[1].kind, .continuous)
        XCTAssertEqual(events[1].duration, 0.5, accuracy: 0.001)
        XCTAssertFalse(rec.isRecording)
    }

    func testAHAPRoundTrip() throws {
        let p = HapticPattern(name: "My rhythm", events: [
            HapticEventSpec(time: 0, intensity: 0.8, sharpness: 0.3),
            HapticEventSpec(time: 0.25, kind: .continuous, duration: 0.4, intensity: 0.5, sharpness: 0.9)])
        let data = try AHAP.encode(p)
        let back = try AHAP.decode(data)
        XCTAssertEqual(back.name, "My rhythm")
        XCTAssertEqual(back.events, p.events)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("HapticContinuous"))
        XCTAssertEqual(AHAP.fileName(for: p), "My rhythm.ahap")
    }

    func testAHAPRejectsOtherFilesAndSkipsAudio() throws {
        XCTAssertThrowsError(try AHAP.decode(Data("{}".utf8))) { XCTAssertEqual($0 as? AHAPError, .notAHAP) }
        let audioOnly = #"{"Version":1.0,"Pattern":[{"Event":{"Time":0,"EventType":"AudioCustom","EventWaveformPath":"x.wav"}}]}"#
        XCTAssertThrowsError(try AHAP.decode(Data(audioOnly.utf8))) { XCTAssertEqual($0 as? AHAPError, .noHapticEvents) }
        let mixed = #"{"Version":1.0,"Pattern":[{"Event":{"Time":0,"EventType":"AudioCustom"}},{"Event":{"Time":0.1,"EventType":"HapticTransient","EventParameters":[{"ParameterID":"HapticIntensity","ParameterValue":0.4}]}}]}"#
        let p = try AHAP.decode(Data(mixed.utf8), fallbackName: "Mix")
        XCTAssertEqual(p.name, "Mix")
        XCTAssertEqual(p.events.first?.intensity, 0.4)
    }

    func testSettingsRoundTripAndDefaults() throws {
        var s = HapticSettings()
        s[.rotor] = CueSettings(patternID: BuiltInPatterns.all[3].id, intensity: 0.5, sharpness: 0.2, motor: .left)
        s.useDevice = false
        let lib = HapticLibrary(settings: s)
        let data = try JSONEncoder().encode(lib)
        let back = try JSONDecoder().decode(HapticLibrary.self, from: data)
        XCTAssertEqual(back, lib)
        XCTAssertEqual(back.settings[.rotor].motor, .left)
        XCTAssertEqual(back.settings[.success], CueSettings())
        let partial = try JSONDecoder().decode(HapticLibrary.self, from: Data(#"{"patterns":[]}"#.utf8))
        XCTAssertEqual(partial.patterns.count, BuiltInPatterns.all.count)
        XCTAssertTrue(partial.settings.enabled)
    }

    func testScaling() {
        let p = BuiltInPatterns.all[0].scaled(intensity: 0.5, sharpness: 2)
        XCTAssertEqual(p.events[2].intensity, 0.5)
        XCTAssertEqual(p.events[2].sharpness, 1.0)
        XCTAssertEqual(BuiltInPatterns.all[3].summary.hasPrefix("6 taps, 3 buzzes"), true)
    }
}

final class CommanderTests: XCTestCase {
    func testDirections() {
        XCTAssertNil(ScrollDirection.from(translationX: 5, translationY: -10))
        XCTAssertEqual(ScrollDirection.from(translationX: 0, translationY: -80), .trackpadScrollUp)
        XCTAssertEqual(ScrollDirection.from(translationX: 90, translationY: 20), .trackpadScrollRight)
        XCTAssertEqual(PinchRotation.pinch(scale: 1.3), .trackpadPinchOut)
        XCTAssertEqual(PinchRotation.pinch(scale: 0.7), .trackpadPinchIn)
        XCTAssertNil(PinchRotation.pinch(scale: 1.05))
        XCTAssertEqual(PinchRotation.rotation(radians: 0.5), .trackpadRotateClockwise)
        XCTAssertEqual(StickDirection.from(x: 0.1, y: -0.9), .controllerStickDown)
        XCTAssertNil(StickDirection.from(x: 0.2, y: 0.3))
    }

    func testSettingsRoundTrip() throws {
        var s = CommanderSettings()
        s[.trackpadSecondaryClick] = CommanderAction(.runShortcut, shortcutID: UUID())
        s.trainerSpeaks = false
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(CommanderSettings.self, from: data), s)
        let empty = try JSONDecoder().decode(CommanderSettings.self, from: Data("{}".utf8))
        XCTAssertTrue(empty.trackpadEnabled)
        XCTAssertEqual(CommanderInput.trackpadInputs.count, 10)
        XCTAssertEqual(CommanderInput.controllerInputs.count, 18)
        XCTAssertEqual(CommanderSettings()[.controllerCross].kind, .activate)
    }
}
