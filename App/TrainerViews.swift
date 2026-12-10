// SPDX-License-Identifier: GPL-2.0-or-later
import RotorPalCore
import SwiftUI

struct TrainerHomeView: View {
    @EnvironmentObject private var haptics: Haptics

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink("Free play pad") { FreePlayView() }
                    NavigationLink("Gesture quiz") { GestureQuizView() }
                    NavigationLink("Keyboard trainer") { KeyboardTrainerView() }
                } header: { Text("Practise").heading() }

                ForEach(LessonCategory.allCases) { category in
                    Section {
                        ForEach(GestureCatalog.lessons(in: category)) { lesson in
                            NavigationLink { GestureLessonView(lesson: lesson) } label: {
                                VStack(alignment: .leading) {
                                    Text(lesson.name)
                                    Text(lesson.effect).font(.footnote).foregroundStyle(.secondary)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    } header: { Text("Lessons: \(category.rawValue)").heading() }
                }

                Section {
                    NavigationLink("What Rotor Pal can and can't hear") { DetectionLimitsView() }
                    NavigationLink("Haptics and feedback settings") { HapticSettingsView() }
                    NavigationLink("Vibration designer") { VibrationDesignerView() }
                    NavigationLink("Trackpad and controller commanders") { CommanderHomeView() }
                } header: { Text("Good to know").heading() }
            }
            .navigationTitle("Trainer")
        }
    }
}

struct FeedbackSettingsView: View {
    @EnvironmentObject private var haptics: Haptics
    @State private var speech = Announcer.shared.enabled

    var body: some View {
        Form {
            Section {
                Text(haptics.statusText)
                Toggle("Haptics", isOn: $haptics.enabled)
                VStack(alignment: .leading) {
                    Text("Haptic strength")
                    Slider(value: $haptics.strength, in: 0.3...1.0, step: 0.1) { Text("Haptic strength") }
                        .accessibilityValue("\(Int(haptics.strength * 100)) percent")
                }
                Button("Test haptics") { haptics.preview() }
                Button("Look again for a game controller") { haptics.configure() }
            } header: { Text("Haptics").heading() }
            Section {
                Toggle("Speak feedback", isOn: $speech)
                    .onChange(of: speech) { _, value in Announcer.shared.enabled = value }
                Text("With VoiceOver on, feedback is spoken by VoiceOver itself, in your own voice and rate.")
                    .font(.footnote)
            } header: { Text("Speech").heading() }
        }
        .navigationTitle("Feedback")
    }
}

struct DetectionLimitsView: View {
    private struct Point: Identifiable { let title: String; let body: String; var id: String { title } }
    private let points: [Point] = [
        Point(title: "The practice pads", body: "VoiceOver normally keeps every gesture for itself. The pads are marked for direct interaction, so while your finger is on a pad VoiceOver hands the raw touches to Rotor Pal. That's how Rotor Pal can name taps, swipes, twists and scrubs. Outside the pads, VoiceOver works normally."),
        Point(title: "Getting out of a pad", body: "Because the pad takes every gesture, a two-finger scrub inside it won't go back. Touch somewhere above the pad, or use the Back button, to get out."),
        Point(title: "Edge gestures", body: "Swipes that start at the very edge of the screen, such as the Home Screen swipe from the bottom or Control Centre from the top-right corner, belong to the system. No app can practise those."),
        Point(title: "Pass-through", body: "Double-tap and hold is recognised from its pattern of a tap followed by a long touch. You won't hear VoiceOver's rising tones inside the pad, because VoiceOver isn't involved there."),
        Point(title: "Keyboard: VO commands", body: "When VoiceOver is running, anything you press while holding Control and Option, or Caps Lock if you use it as the VO key, goes straight to VoiceOver. iPadOS never passes it on to apps. Rotor Pal watches the Game Controller keyboard feed too, which sometimes still sees the keys. If it doesn't, the drill lets you press the command, listen to what VoiceOver does, then choose I did it."),
        Point(title: "Keyboard: Quick Nav and system keys", body: "Quick Nav arrow chords, single-letter Quick Nav, Escape, Command Tab, Command Space and Globe shortcuts are taken by VoiceOver or iPadOS before any app sees them."),
        Point(title: "Haptics on iPad", body: "iPads have no Taptic Engine, so they can't vibrate. Rotor Pal plays its haptics on a connected game controller with rumble instead, or on iPhone, which works straight away."),
    ]

    var body: some View {
        List(points) { item in
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.headline).heading()
                Text(item.body)
            }
            .accessibilityElement(children: .combine)
        }
        .navigationTitle("What Rotor Pal can hear")
    }
}

struct GestureQuizView: View {
    @State private var questions: [QuizQuestion] = []
    @State private var index = 0
    @State private var score = QuizScore()
    @State private var answered = false
    @State private var feedback = ""
    @State private var includePerform = true

    private var current: QuizQuestion? { questions.indices.contains(index) ? questions[index] : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let q = current {
                Text("Question \(index + 1) of \(questions.count)").font(.subheadline).heading()
                Text(q.prompt).font(.title3)
                if !feedback.isEmpty { Text(feedback).font(.headline).accessibilityLabel("Result: \(feedback)") }
                if q.style == .perform {
                    if !answered {
                        PracticePad(label: "Answer pad", hint: "Do the gesture here.") { gesture in
                            guard !answered, let lesson = GestureCatalog.lessons.first(where: { $0.id == q.lessonID }) else { return }
                            mark(lesson.isMatch(gesture), correctText: lesson.name, attempted: gesture.spokenName)
                        }
                        .frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
                        Button("Skip this one") { mark(false, correctText: lessonName(q), attempted: nil) }
                    }
                } else {
                    ForEach(Array(q.choices.enumerated()), id: \.offset) { i, choice in
                        Button { mark(i == q.answerIndex, correctText: q.choices[q.answerIndex], attempted: nil) } label: {
                            Text(choice).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        .disabled(answered)
                        .accessibilityLabel("Choice \(i + 1): \(choice)")
                    }
                }
                if answered {
                    Button(index + 1 < questions.count ? "Next question" : "See my score") { next() }
                        .buttonStyle(.borderedProminent)
                }
                Spacer()
            } else if !questions.isEmpty {
                Text("All done!").font(.title).heading()
                Text("You got \(score.summary)")
                Button("New quiz") { start() }.buttonStyle(.borderedProminent)
                Spacer()
            } else {
                Text("Ten questions, mixing multiple choice and doing the gesture on a pad.")
                Toggle("Include do-the-gesture questions", isOn: $includePerform)
                Button("Start quiz") { start() }.buttonStyle(.borderedProminent)
                Spacer()
            }
        }
        .padding()
        .navigationTitle("Gesture quiz")
    }

    private func lessonName(_ q: QuizQuestion) -> String { GestureCatalog.lessons.first { $0.id == q.lessonID }?.name ?? "" }

    private func start() {
        questions = QuizBuilder.build(count: 10, seed: UInt64.random(in: 0...UInt64.max), includePerform: includePerform)
        index = 0; score = QuizScore(); answered = false; feedback = ""
    }

    private func mark(_ right: Bool, correctText: String, attempted: String?) {
        answered = true
        score.record(right)
        if right {
            feedback = "Correct!"
            Haptics.shared.success()
        } else {
            feedback = (attempted.map { "You did a \($0.lowercased()). " } ?? "Not quite. ") + "The answer is: \(correctText)."
            Haptics.shared.miss()
        }
        Announcer.shared.say(feedback)
    }

    private func next() {
        index += 1; answered = false; feedback = ""
        if let q = current { Announcer.shared.say(q.prompt, interrupt: false) }
        else { Announcer.shared.say("All done. You got \(score.summary)") }
    }
}
