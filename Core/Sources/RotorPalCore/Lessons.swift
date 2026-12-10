// SPDX-License-Identifier: GPL-2.0-or-later
// Gesture and keyboard lessons. All descriptions are original wording for Rotor Pal.

import Foundation

public enum LessonCategory: String, Codable, CaseIterable, Identifiable {
    case basics = "Getting around"
    case rotor = "Rotor"
    case reading = "Reading and speech"
    case scrolling = "Scrolling and pages"
    case extras = "Handy extras"
    public var id: String { rawValue }
}

public struct GestureLesson: Identifiable, Equatable {
    public var id: String
    public var category: LessonCategory
    public var target: RecognizedGesture
    /// What the screen reader does with this gesture.
    public var effect: String
    /// How to perform it, in plain words.
    public var howTo: String
    /// True when the practice pad can recognise this gesture.
    public var detectable: Bool

    public var name: String { target.spokenName }

    public init(id: String, category: LessonCategory, target: RecognizedGesture, effect: String, howTo: String, detectable: Bool = true) {
        self.id = id; self.category = category; self.target = target; self.effect = effect; self.howTo = howTo; self.detectable = detectable
    }

    /// Whether a recognised gesture counts as this lesson's gesture.
    public func isMatch(_ g: RecognizedGesture) -> Bool {
        guard g.kind == target.kind, g.fingers == target.fingers else { return false }
        switch target.kind {
        case .tap:
            guard g.taps == target.taps else { return false }
            if let edge = target.edge, edge != .middle { return g.edge == edge }
            return true
        case .tapAndHold: return g.taps == target.taps
        case .swipe: return g.direction == target.direction
        case .rotate: return target.clockwise == nil || g.clockwise == target.clockwise
        case .pinch: return target.closing == nil || g.closing == target.closing
        default: return true
        }
    }
}

public enum GestureCatalog {
    static func tap(_ f: Int, _ t: Int, edge: ScreenEdge? = nil) -> RecognizedGesture { RecognizedGesture(kind: .tap, fingers: f, taps: t, edge: edge) }
    static func swipe(_ f: Int, _ d: SwipeDirection) -> RecognizedGesture { RecognizedGesture(kind: .swipe, fingers: f, direction: d) }

    public static let lessons: [GestureLesson] = [
        GestureLesson(id: "tap1", category: .basics, target: tap(1, 1),
                      effect: "Speaks whatever is under your finger and moves the screen reader's focus there.",
                      howTo: "Touch the glass briefly with one finger and lift straight away."),
        GestureLesson(id: "dtap1", category: .basics, target: tap(1, 2),
                      effect: "Activates the focused item, like pressing a button or opening an app.",
                      howTo: "Two quick taps with one finger, anywhere on the screen."),
        GestureLesson(id: "ttap1", category: .basics, target: tap(1, 3),
                      effect: "Opens extra options for the focused item, the same as a long press for a sighted person.",
                      howTo: "Three quick taps with one finger."),
        GestureLesson(id: "swr1", category: .basics, target: swipe(1, .right),
                      effect: "Moves focus to the next item.",
                      howTo: "Flick one finger to the right. A short, quick flick works better than a long slide."),
        GestureLesson(id: "swl1", category: .basics, target: swipe(1, .left),
                      effect: "Moves focus back to the previous item.",
                      howTo: "Flick one finger to the left."),
        GestureLesson(id: "drag1", category: .basics, target: RecognizedGesture(kind: .drag, fingers: 1),
                      effect: "Explores the screen. Items are read out as your finger slides over them.",
                      howTo: "Keep one finger on the glass and move it slowly around."),
        GestureLesson(id: "split", category: .basics, target: RecognizedGesture(kind: .splitTap, fingers: 2),
                      effect: "Activates the item under your first finger without lifting it. Great for typing while exploring.",
                      howTo: "Rest one finger on an item, then tap anywhere with a second finger while the first stays down."),
        GestureLesson(id: "dth1", category: .basics, target: RecognizedGesture(kind: .tapAndHold, fingers: 1, taps: 2),
                      effect: "Passes your next movement straight to the app, for dragging a slider, moving an icon or drawing.",
                      howTo: "Tap once, then on the second tap keep your finger down until you hear a rising set of tones."),

        GestureLesson(id: "rotcw", category: .rotor, target: RecognizedGesture(kind: .rotate, fingers: 2, clockwise: true),
                      effect: "Turns the rotor forward to the next option, such as Headings, Links, Characters or Speaking Rate.",
                      howTo: "Place two fingers a little apart and twist them clockwise, as if turning a small dial."),
        GestureLesson(id: "rotacw", category: .rotor, target: RecognizedGesture(kind: .rotate, fingers: 2, clockwise: false),
                      effect: "Turns the rotor back to the previous option.",
                      howTo: "Twist two fingers anticlockwise."),
        GestureLesson(id: "swd1", category: .rotor, target: swipe(1, .down),
                      effect: "Jumps forward by whatever the rotor is set to, for example the next heading. On a slider or picker it lowers the value.",
                      howTo: "Flick one finger downward."),
        GestureLesson(id: "swu1", category: .rotor, target: swipe(1, .up),
                      effect: "Jumps back by the rotor setting, or raises the value of a slider or picker.",
                      howTo: "Flick one finger upward."),

        GestureLesson(id: "swu2", category: .reading, target: swipe(2, .up),
                      effect: "Reads the whole screen starting from the very top.",
                      howTo: "Flick two fingers, side by side, upward."),
        GestureLesson(id: "swd2", category: .reading, target: swipe(2, .down),
                      effect: "Reads everything from the focused item onward.",
                      howTo: "Flick two fingers downward."),
        GestureLesson(id: "tap2", category: .reading, target: tap(2, 1),
                      effect: "Pauses speech. Do it again to carry on.",
                      howTo: "Tap once with two fingers together."),
        GestureLesson(id: "dtap2", category: .reading, target: tap(2, 2),
                      effect: "The 'magic tap': plays or pauses media, answers or hangs up a call, or starts and stops a timer, depending on the app.",
                      howTo: "Double-tap with two fingers."),
        GestureLesson(id: "ttap2", category: .reading, target: tap(2, 3),
                      effect: "Opens the item chooser, a searchable list of everything on screen.",
                      howTo: "Triple-tap with two fingers."),
        GestureLesson(id: "scrub", category: .reading, target: RecognizedGesture(kind: .scrub, fingers: 2),
                      effect: "Goes back, closes a pop-up or dismisses an alert.",
                      howTo: "With two fingers down, quickly move back and forth three times, like drawing a Z or scrubbing a spot."),
        GestureLesson(id: "dth2", category: .reading, target: RecognizedGesture(kind: .tapAndHold, fingers: 2, taps: 2),
                      effect: "Lets you give the focused item your own label, handy for unlabelled buttons.",
                      howTo: "Double-tap with two fingers and keep them down on the second tap."),

        GestureLesson(id: "swu3", category: .scrolling, target: swipe(3, .up),
                      effect: "Scrolls forward one page, so content further down comes into view.",
                      howTo: "Flick three fingers upward."),
        GestureLesson(id: "swd3", category: .scrolling, target: swipe(3, .down),
                      effect: "Scrolls back one page toward the top.",
                      howTo: "Flick three fingers downward."),
        GestureLesson(id: "swl3", category: .scrolling, target: swipe(3, .left),
                      effect: "Moves to the next page sideways, such as the next Home Screen page.",
                      howTo: "Flick three fingers to the left."),
        GestureLesson(id: "swr3", category: .scrolling, target: swipe(3, .right),
                      effect: "Moves to the previous page sideways.",
                      howTo: "Flick three fingers to the right."),
        GestureLesson(id: "tap3", category: .scrolling, target: tap(3, 1),
                      effect: "Tells you where you are, such as the page number or which rows are showing.",
                      howTo: "Tap once with three fingers."),
        GestureLesson(id: "tap4top", category: .scrolling, target: tap(4, 1, edge: .top),
                      effect: "Jumps to the first item on the screen.",
                      howTo: "Tap with four fingers near the top of the screen."),
        GestureLesson(id: "tap4bot", category: .scrolling, target: tap(4, 1, edge: .bottom),
                      effect: "Jumps to the last item on the screen.",
                      howTo: "Tap with four fingers near the bottom of the screen."),

        GestureLesson(id: "dtap3", category: .extras, target: tap(3, 2),
                      effect: "Mutes or unmutes the screen reader's speech.",
                      howTo: "Double-tap with three fingers."),
        GestureLesson(id: "ttap3", category: .extras, target: tap(3, 3),
                      effect: "Turns Screen Curtain on or off, which blacks out the display for privacy and battery.",
                      howTo: "Triple-tap with three fingers."),
        GestureLesson(id: "qtap3", category: .extras, target: tap(3, 4),
                      effect: "Copies the last thing spoken to the clipboard.",
                      howTo: "Four quick taps with three fingers."),
        GestureLesson(id: "dtap4", category: .extras, target: tap(4, 2),
                      effect: "Starts the built-in gesture practice, where every gesture is named instead of performed. Scrub with two fingers to leave it.",
                      howTo: "Double-tap with four fingers."),
    ]

    public static func lessons(in category: LessonCategory) -> [GestureLesson] { lessons.filter { $0.category == category } }

    public static func lesson(matching g: RecognizedGesture) -> GestureLesson? { lessons.first { $0.isMatch(g) } }
}

// MARK: - Keyboard

public enum KeyModifier: String, Codable, CaseIterable, Comparable {
    case control, option, command, shift, capsLock, function
    public static func < (a: KeyModifier, b: KeyModifier) -> Bool { allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)! }
    public var spoken: String {
        switch self {
        case .control: return "Control"
        case .option: return "Option"
        case .command: return "Command"
        case .shift: return "Shift"
        case .capsLock: return "Caps Lock"
        case .function: return "Fn"
        }
    }
}

/// One key press as the app saw it. Key names are normalised: "a", "space", "left", "right", "up", "down", "escape", "return", "tab", "-", "/" and so on.
public struct KeyStroke: Equatable, Hashable {
    public var key: String
    public var modifiers: Set<KeyModifier>
    public init(key: String, modifiers: Set<KeyModifier>) { self.key = key.lowercased(); self.modifiers = modifiers }

    public var spoken: String {
        let mods = modifiers.sorted().map(\.spoken)
        return (mods + [KeyNames.spoken(key)]).joined(separator: " ")
    }
}

public enum KeyNames {
    public static func spoken(_ key: String) -> String {
        switch key.lowercased() {
        case "space", " ": return "Space"
        case "left": return "Left Arrow"
        case "right": return "Right Arrow"
        case "up": return "Up Arrow"
        case "down": return "Down Arrow"
        case "escape": return "Escape"
        case "return", "enter": return "Return"
        case "tab": return "Tab"
        case "delete", "backspace": return "Delete"
        case "-": return "Hyphen"
        case "/": return "Slash"
        case ";": return "Semicolon"
        case ",": return "Comma"
        case ".": return "Full stop"
        case "'": return "Apostrophe"
        case "": return "a modifier key"
        default: return key.count == 1 ? key.uppercased() : GestureWords.capitalised(key)
        }
    }
}

public struct KeyCommandLesson: Identifiable, Equatable {
    public var id: String
    /// Uses the screen reader modifier (Control+Option, or Caps Lock if set up that way).
    public var usesVO: Bool
    public var extraModifiers: Set<KeyModifier>
    public var key: String
    public var effect: String
    /// True if the screen reader or the system normally consumes this combination, so the app cannot see it while the screen reader is running.
    public var interceptedWhenScreenReaderOn: Bool
    public var note: String?

    public init(id: String, usesVO: Bool = true, extra: Set<KeyModifier> = [], key: String, effect: String, intercepted: Bool? = nil, note: String? = nil) {
        self.id = id; self.usesVO = usesVO; self.extraModifiers = extra; self.key = key.lowercased(); self.effect = effect
        self.interceptedWhenScreenReaderOn = intercepted ?? usesVO; self.note = note
    }

    public var spokenCombo: String {
        var parts: [String] = []
        if extraModifiers.contains(.function) { parts.append("Fn") }
        if usesVO { parts.append("VO") }
        parts += extraModifiers.subtracting([.function]).sorted().map(\.spoken)
        parts.append(KeyNames.spoken(key))
        return parts.joined(separator: " ")
    }

    public func matches(_ s: KeyStroke) -> Bool {
        guard s.key == key else { return false }
        var mods = s.modifiers
        if usesVO {
            if mods.isSuperset(of: [.control, .option]) {
                mods.subtract([.control, .option])
            } else if mods.contains(.capsLock) {
                mods.remove(.capsLock)
            } else {
                return false
            }
        } else {
            mods.remove(.capsLock)
        }
        return mods == extraModifiers
    }
}

public enum KeyboardCatalog {
    public static let lessons: [KeyCommandLesson] = [
        KeyCommandLesson(id: "next", key: "right", effect: "Move to the next item."),
        KeyCommandLesson(id: "prev", key: "left", effect: "Move to the previous item."),
        KeyCommandLesson(id: "activate", key: "space", effect: "Activate the focused item, the keyboard version of a double-tap."),
        KeyCommandLesson(id: "readall", key: "a", effect: "Read everything from the focused item onward."),
        KeyCommandLesson(id: "readtop", key: "b", effect: "Read from the top of the screen."),
        KeyCommandLesson(id: "rotornext", extra: [.command], key: "right", effect: "Turn the rotor to its next option."),
        KeyCommandLesson(id: "rotorprev", extra: [.command], key: "left", effect: "Turn the rotor to its previous option."),
        KeyCommandLesson(id: "rotordown", extra: [.command], key: "down", effect: "Jump forward by the rotor option, or lower a value."),
        KeyCommandLesson(id: "rotorup", extra: [.command], key: "up", effect: "Jump back by the rotor option, or raise a value."),
        KeyCommandLesson(id: "home", key: "h", effect: "Go to the Home Screen."),
        KeyCommandLesson(id: "chooser", key: "i", effect: "Open the item chooser to search for something on screen."),
        KeyCommandLesson(id: "status", key: "m", effect: "Move to the status bar at the top of the screen."),
        KeyCommandLesson(id: "speech", key: "s", effect: "Turn speech off or on."),
        KeyCommandLesson(id: "curtain", extra: [.shift], key: "s", effect: "Turn Screen Curtain off or on."),
        KeyCommandLesson(id: "copy", extra: [.shift], key: "c", effect: "Copy the last thing spoken to the clipboard."),
        KeyCommandLesson(id: "magic", key: "-", effect: "The magic tap: play or pause, answer or hang up."),
        KeyCommandLesson(id: "help", key: "k", effect: "Start keyboard help, where each key you press is described instead of performed. Press Escape to leave."),
        KeyCommandLesson(id: "notif", extra: [.function], key: "up", effect: "Open Notification Centre.", note: "Needs a keyboard with an Fn or Globe key."),
        KeyCommandLesson(id: "control", extra: [.function], key: "down", effect: "Open Control Centre.", note: "Needs a keyboard with an Fn or Globe key."),
        KeyCommandLesson(id: "escape", usesVO: false, key: "escape", effect: "Go back or close, like the two-finger scrub.", intercepted: true,
                         note: "The screen reader usually handles Escape itself, so the app often won't hear it."),
        KeyCommandLesson(id: "quicknav", usesVO: false, key: "right", effect: "Pressing Left Arrow and Right Arrow together turns Quick Nav on or off. With Quick Nav on, the arrow keys move around without holding VO.", intercepted: true,
                         note: "Rotor Pal can't confirm this one: the two-arrow chord goes straight to the screen reader."),
        KeyCommandLesson(id: "tab", usesVO: false, key: "tab", effect: "Move to the next control in many apps. Shift Tab goes back.", intercepted: false),
        KeyCommandLesson(id: "cmdtab", usesVO: false, extra: [.command], key: "tab", effect: "Switch between recent apps.", intercepted: true,
                         note: "This is a system shortcut, so the app never sees it."),
        KeyCommandLesson(id: "cmdspace", usesVO: false, extra: [.command], key: "space", effect: "Open Spotlight search.", intercepted: true,
                         note: "This is a system shortcut, so the app never sees it."),
    ]
}

// MARK: - Quiz

/// Small deterministic random generator so quizzes can be tested.
public struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    public init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

public struct QuizQuestion: Identifiable, Equatable {
    public enum Style: String, Equatable { case whichGesture, whatDoesItDo, perform }
    public var id: String
    public var style: Style
    public var prompt: String
    public var choices: [String]
    public var answerIndex: Int
    public var lessonID: String
}

public enum QuizBuilder {
    /// Builds a mix of multiple-choice and "perform it" questions.
    public static func build(count: Int, seed: UInt64, lessons: [GestureLesson] = GestureCatalog.lessons, includePerform: Bool = true) -> [QuizQuestion] {
        var rng = SeededGenerator(seed: seed)
        let pool = lessons.shuffled(using: &rng)
        var questions: [QuizQuestion] = []
        for (i, lesson) in pool.prefix(max(0, count)).enumerated() {
            let styles: [QuizQuestion.Style] = includePerform && lesson.detectable ? [.whichGesture, .whatDoesItDo, .perform] : [.whichGesture, .whatDoesItDo]
            let style = styles[Int(rng.next() % UInt64(styles.count))]
            let others = lessons.filter { $0.id != lesson.id }.shuffled(using: &rng).prefix(3)
            switch style {
            case .perform:
                questions.append(QuizQuestion(id: "q\(i)", style: .perform,
                                              prompt: "Do the gesture that does this: \(lesson.effect)",
                                              choices: [], answerIndex: 0, lessonID: lesson.id))
            case .whichGesture:
                var choices = others.map(\.name) + [lesson.name]
                choices.shuffle(using: &rng)
                questions.append(QuizQuestion(id: "q\(i)", style: .whichGesture,
                                              prompt: "Which gesture does this? \(lesson.effect)",
                                              choices: choices, answerIndex: choices.firstIndex(of: lesson.name)!, lessonID: lesson.id))
            case .whatDoesItDo:
                var choices = others.map(\.effect) + [lesson.effect]
                choices.shuffle(using: &rng)
                questions.append(QuizQuestion(id: "q\(i)", style: .whatDoesItDo,
                                              prompt: "What does a \(lesson.name.lowercased()) do?",
                                              choices: choices, answerIndex: choices.firstIndex(of: lesson.effect)!, lessonID: lesson.id))
            }
        }
        return questions
    }
}

public struct QuizScore: Equatable, Codable {
    public var correct = 0
    public var attempted = 0
    public init() {}
    public mutating func record(_ right: Bool) { attempted += 1; if right { correct += 1 } }
    public var summary: String {
        guard attempted > 0 else { return "No answers yet." }
        let pct = Int((Double(correct) / Double(attempted) * 100).rounded())
        return "\(correct) out of \(attempted), \(pct) percent."
    }
}
