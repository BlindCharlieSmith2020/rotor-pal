// SPDX-License-Identifier: GPL-2.0-or-later
// A touch surface that VoiceOver passes raw touches to (direct interaction), so gestures can be named.

import RotorPalCore
import SwiftUI
import UIKit

final class TouchCaptureView: UIView {
    var onGroup: ((ContactGroup) -> Void)?
    var onFingerDown: ((Int) -> Void)?

    private var active: [ObjectIdentifier: [TouchPoint]] = [:]
    private var finished: [[TouchPoint]] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isExclusiveTouch = true
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 16
        layer.borderWidth = 2
        layer.borderColor = UIColor.tintColor.cgColor
        isAccessibilityElement = true
        accessibilityTraits = [.allowsDirectInteraction]
        // iOS 17+: VoiceOver stays quiet while you touch the pad, so the gesture names aren't talked over.
        accessibilityDirectTouchOptions = [.silentOnTouch]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func point(_ t: UITouch) -> TouchPoint {
        let p = t.location(in: self)
        return TouchPoint(x: Double(p.x), y: Double(p.y), time: t.timestamp)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { active[ObjectIdentifier(t)] = [point(t)] }
        onFingerDown?(active.count + finished.count)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let key = ObjectIdentifier(t)
            let samples = event?.coalescedTouches(for: t) ?? [t]
            for s in samples { active[key, default: []].append(point(s)) }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }

    private func finish(_ touches: Set<UITouch>) {
        for t in touches {
            let key = ObjectIdentifier(t)
            var track = active.removeValue(forKey: key) ?? []
            track.append(point(t))
            finished.append(track)
        }
        if active.isEmpty && !finished.isEmpty {
            let group = ContactGroup(fingers: finished.map(FingerTrack.init(points:)), areaHeight: Double(bounds.height))
            finished = []
            onGroup?(group)
        }
    }
}

struct PracticePad: UIViewRepresentable {
    var label: String
    var hint: String
    var onGesture: (RecognizedGesture) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> TouchCaptureView {
        let view = TouchCaptureView()
        let coordinator = context.coordinator
        view.onGroup = { coordinator.handle($0) }
        view.onFingerDown = { count in
            coordinator.cancelFlush()
            Task { @MainActor in Haptics.shared.fingerDown(count: count) }
        }
        return view
    }

    func updateUIView(_ view: TouchCaptureView, context: Context) {
        context.coordinator.onGesture = onGesture
        view.accessibilityLabel = label
        view.accessibilityHint = hint
    }

    final class Coordinator {
        var onGesture: ((RecognizedGesture) -> Void)?
        private var accumulator = GestureAccumulator()
        private var flushWork: DispatchWorkItem?

        func cancelFlush() { flushWork?.cancel(); flushWork = nil }

        func handle(_ group: ContactGroup) {
            cancelFlush()
            for gesture in accumulator.feed(group) { onGesture?(gesture) }
            guard let deadline = accumulator.flushDeadline else { return }
            let delay = max(0, deadline - ProcessInfo.processInfo.systemUptime) + 0.02
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                if let gesture = self.accumulator.flush(now: ProcessInfo.processInfo.systemUptime) { self.onGesture?(gesture) }
            }
            flushWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    }
}

/// Free play: any gesture is named, along with what VoiceOver would do.
struct FreePlayView: View {
    @State private var log: [String] = []
    @State private var count = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Touch the pad below, then try any gesture. Rotor Pal names it, tells you what VoiceOver would do, and plays a matching haptic. To leave, touch above the pad or use the Back button.")
                .font(.callout)
            Text(log.first ?? "Nothing yet.")
                .font(.headline)
                .accessibilityLabel("Last gesture: \(log.first ?? "nothing yet")")
            PracticePad(label: "Practice pad", hint: "Gestures here are named, not performed.") { gesture in
                count += 1
                let lesson = GestureCatalog.lesson(matching: gesture)
                let text = lesson.map { "\(gesture.spokenName). \($0.effect)" } ?? "\(gesture.spokenName). VoiceOver doesn't use this one."
                log.insert(text, at: 0)
                if log.count > 20 { log.removeLast() }
                Haptics.shared.play(gesture: gesture)
                Announcer.shared.say(text)
            }
            .frame(maxWidth: .infinity, minHeight: 320, maxHeight: .infinity)
        }
        .padding()
        .navigationTitle("Free play")
        .toolbar {
            Button("Clear") { log = []; count = 0 }
        }
    }
}

/// One gesture lesson with a practice pad that checks your attempt.
struct GestureLessonView: View {
    let lesson: GestureLesson
    @State private var streak = 0
    @State private var feedback = "Waiting for your first try."

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                Text(lesson.name).font(.title2.bold()).heading()
                Text("What it does: \(lesson.effect)")
                Text("How: \(lesson.howTo)")
                Text(feedback).font(.headline)
                    .accessibilityLabel("Result: \(feedback)")
                if streak > 0 { Text("Streak: \(streak) in a row") }
            }
            HStack {
                Button("Feel it") { Haptics.shared.play(gesture: lesson.target) }
                    .accessibilityHint("Plays the haptic pattern for this gesture.")
                Button("Read again") { Announcer.shared.say("\(lesson.name). \(lesson.howTo)") }
            }
            .buttonStyle(.bordered)
            PracticePad(label: "Practice pad for \(lesson.name)", hint: lesson.howTo) { gesture in
                if lesson.isMatch(gesture) {
                    streak += 1
                    feedback = "Yes! \(gesture.spokenName)."
                    Haptics.shared.success()
                    Announcer.shared.say(streak > 1 ? "Yes! \(streak) in a row." : "Yes! That's it.")
                } else {
                    streak = 0
                    feedback = "That was a \(gesture.spokenName.lowercased()). Try again."
                    Haptics.shared.miss()
                    Announcer.shared.say("That was a \(gesture.spokenName.lowercased()). Try again.")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 300, maxHeight: .infinity)
        }
        .padding()
        .navigationTitle(lesson.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
