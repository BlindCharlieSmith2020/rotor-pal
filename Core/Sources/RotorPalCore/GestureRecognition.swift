// Rotor Pal - a companion for practising and recording screen reader skills.
// SPDX-License-Identifier: GPL-2.0-or-later
//
// Pure gesture classification. The app feeds finished "contact groups" (everything
// from the first finger down until the last finger up) into GestureAccumulator,
// which combines quick repeated taps into double, triple and quadruple taps.

import Foundation

public struct TouchPoint: Equatable, Codable {
    public var x: Double
    public var y: Double
    public var time: TimeInterval
    public init(x: Double, y: Double, time: TimeInterval) { self.x = x; self.y = y; self.time = time }
}

/// The full path of one finger.
public struct FingerTrack: Equatable {
    public var points: [TouchPoint]
    public init(points: [TouchPoint]) { self.points = points }

    public var start: TouchPoint? { points.first }
    public var end: TouchPoint? { points.last }
    public var duration: TimeInterval { (end?.time ?? 0) - (start?.time ?? 0) }
    public var dx: Double { (end?.x ?? 0) - (start?.x ?? 0) }
    public var dy: Double { (end?.y ?? 0) - (start?.y ?? 0) }
    public var distance: Double { (dx * dx + dy * dy).squareRoot() }

    /// Number of times the horizontal direction flips by a meaningful amount.
    public func horizontalReversals(threshold: Double = 18) -> Int {
        guard points.count > 2 else { return 0 }
        var reversals = 0
        var direction = 0 // -1 left, 1 right
        var anchor = points[0].x
        for p in points.dropFirst() {
            let delta = p.x - anchor
            if abs(delta) < threshold { continue }
            let newDirection = delta > 0 ? 1 : -1
            if direction != 0 && newDirection != direction { reversals += 1 }
            direction = newDirection
            anchor = p.x
        }
        return reversals
    }
}

/// One finished contact: from first touch down to last touch up.
public struct ContactGroup: Equatable {
    public var fingers: [FingerTrack]
    /// Height of the practice area, used to tell "top" from "bottom" taps.
    public var areaHeight: Double
    public init(fingers: [FingerTrack], areaHeight: Double) { self.fingers = fingers; self.areaHeight = areaHeight }

    public var fingerCount: Int { fingers.count }
    public var startTime: TimeInterval { fingers.compactMap { $0.start?.time }.min() ?? 0 }
    public var endTime: TimeInterval { fingers.compactMap { $0.end?.time }.max() ?? 0 }
    public var duration: TimeInterval { endTime - startTime }
    public var maxDistance: Double { fingers.map(\.distance).max() ?? 0 }
    public var averageDX: Double { fingers.isEmpty ? 0 : fingers.map(\.dx).reduce(0, +) / Double(fingers.count) }
    public var averageDY: Double { fingers.isEmpty ? 0 : fingers.map(\.dy).reduce(0, +) / Double(fingers.count) }
    public var centroidY: Double {
        let ys = fingers.compactMap { $0.start?.y }
        return ys.isEmpty ? 0 : ys.reduce(0, +) / Double(ys.count)
    }
}

public enum SwipeDirection: String, Codable, CaseIterable { case up, down, left, right }
public enum ScreenEdge: String, Codable { case top, bottom, middle }

/// The basic shape of a single contact group, before tap counting.
public enum ContactShape: Equatable {
    case tap(fingers: Int, edge: ScreenEdge)
    case hold(fingers: Int)
    case swipe(fingers: Int, direction: SwipeDirection)
    case drag(fingers: Int)
    case scrub
    case rotate(clockwise: Bool)
    case pinch(closing: Bool)
    case splitTap
}

public struct GestureThresholds: Equatable {
    public var tapMaxDuration: TimeInterval = 0.35
    public var tapMaxMovement: Double = 22
    public var holdMinDuration: TimeInterval = 0.5
    public var swipeMinDistance: Double = 45
    public var swipeMaxDuration: TimeInterval = 0.7
    public var multiTapWindow: TimeInterval = 0.35
    public var rotateMinDegrees: Double = 30
    public var pinchMinRatio: Double = 0.3
    public init() {}
}

public enum ContactClassifier {
    public static func classify(_ group: ContactGroup, thresholds t: GestureThresholds = GestureThresholds()) -> ContactShape? {
        let n = group.fingerCount
        guard n > 0 else { return nil }

        if n == 2, let split = splitTap(group, t) { return split }

        if n == 2 {
            if let rotation = rotationDegrees(group), abs(rotation) >= t.rotateMinDegrees {
                return .rotate(clockwise: rotation > 0)
            }
            if let ratio = spreadRatio(group), abs(ratio - 1) >= t.pinchMinRatio,
               group.maxDistance >= t.tapMaxMovement,
               abs(group.averageDX) < t.swipeMinDistance, abs(group.averageDY) < t.swipeMinDistance {
                return .pinch(closing: ratio < 1)
            }
            if group.fingers.allSatisfy({ $0.horizontalReversals() >= 2 }) ||
                group.fingers.map({ $0.horizontalReversals() }).reduce(0, +) >= 3 {
                return .scrub
            }
        }

        if group.maxDistance <= t.tapMaxMovement {
            if group.duration <= t.tapMaxDuration { return .tap(fingers: n, edge: edge(of: group)) }
            if group.duration >= t.holdMinDuration { return .hold(fingers: n) }
            return .tap(fingers: n, edge: edge(of: group))
        }

        let dx = group.averageDX, dy = group.averageDY
        let travel = max(abs(dx), abs(dy))
        if travel >= t.swipeMinDistance && group.duration <= t.swipeMaxDuration {
            let direction: SwipeDirection = abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up)
            return .swipe(fingers: n, direction: direction)
        }
        return .drag(fingers: n)
    }

    static func edge(of group: ContactGroup) -> ScreenEdge {
        guard group.areaHeight > 0 else { return .middle }
        let ratio = group.centroidY / group.areaHeight
        if ratio < 0.33 { return .top }
        if ratio > 0.67 { return .bottom }
        return .middle
    }

    /// One finger stays down while a second finger taps briefly.
    static func splitTap(_ group: ContactGroup, _ t: GestureThresholds) -> ContactShape? {
        let sorted = group.fingers.sorted { ($0.start?.time ?? 0) < ($1.start?.time ?? 0) }
        guard sorted.count == 2 else { return nil }
        let anchor = sorted[0], tapper = sorted[1]
        guard let aStart = anchor.start?.time, let tStart = tapper.start?.time,
              let aEnd = anchor.end?.time, let tEnd = tapper.end?.time else { return nil }
        let lateStart = tStart - aStart >= 0.15
        let shortTap = tapper.duration <= t.tapMaxDuration && tapper.distance <= t.tapMaxMovement * 2
        let anchorOutlasts = aEnd >= tEnd - 0.05
        return (lateStart && shortTap && anchorOutlasts) ? .splitTap : nil
    }

    /// Angle change of the line between two fingers, in degrees. Positive is clockwise on screen (y grows downward).
    static func rotationDegrees(_ group: ContactGroup) -> Double? {
        guard group.fingers.count == 2,
              let a0 = group.fingers[0].start, let b0 = group.fingers[1].start,
              let a1 = group.fingers[0].end, let b1 = group.fingers[1].end else { return nil }
        let start = atan2(b0.y - a0.y, b0.x - a0.x)
        let end = atan2(b1.y - a1.y, b1.x - a1.x)
        var delta = (end - start) * 180 / .pi
        while delta > 180 { delta -= 360 }
        while delta < -180 { delta += 360 }
        return delta
    }

    static func spreadRatio(_ group: ContactGroup) -> Double? {
        guard group.fingers.count == 2,
              let a0 = group.fingers[0].start, let b0 = group.fingers[1].start,
              let a1 = group.fingers[0].end, let b1 = group.fingers[1].end else { return nil }
        let d0 = ((b0.x - a0.x) * (b0.x - a0.x) + (b0.y - a0.y) * (b0.y - a0.y)).squareRoot()
        let d1 = ((b1.x - a1.x) * (b1.x - a1.x) + (b1.y - a1.y) * (b1.y - a1.y)).squareRoot()
        guard d0 > 1 else { return nil }
        return d1 / d0
    }
}

/// A fully recognised gesture, with taps counted.
public struct RecognizedGesture: Equatable, Hashable, Codable {
    public enum Kind: String, Codable { case tap, tapAndHold, hold, swipe, drag, scrub, rotate, pinch, splitTap }
    public var kind: Kind
    public var fingers: Int
    public var taps: Int
    public var direction: SwipeDirection?
    public var edge: ScreenEdge?
    public var clockwise: Bool?
    public var closing: Bool?

    public init(kind: Kind, fingers: Int, taps: Int = 0, direction: SwipeDirection? = nil, edge: ScreenEdge? = nil, clockwise: Bool? = nil, closing: Bool? = nil) {
        self.kind = kind; self.fingers = fingers; self.taps = taps; self.direction = direction
        self.edge = edge; self.clockwise = clockwise; self.closing = closing
    }

    /// Plain-language name, e.g. "Three-finger double-tap".
    public var spokenName: String {
        let f = GestureWords.fingers(fingers)
        switch kind {
        case .tap:
            var name = "\(f) \(GestureWords.taps(taps))"
            if fingers == 4, let edge, edge != .middle { name += " near the \(edge.rawValue)" }
            return GestureWords.capitalised(name)
        case .tapAndHold:
            return GestureWords.capitalised("\(f) \(GestureWords.taps(max(taps, 1))) and hold")
        case .hold: return GestureWords.capitalised("\(f) touch and hold")
        case .swipe: return GestureWords.capitalised("\(f) swipe \(direction?.rawValue ?? "")")
        case .drag: return GestureWords.capitalised("\(f) drag")
        case .scrub: return "Two-finger scrub"
        case .rotate: return "Two-finger twist " + ((clockwise ?? true) ? "clockwise" : "anticlockwise")
        case .pinch: return "Two-finger pinch " + ((closing ?? true) ? "in" : "out")
        case .splitTap: return "Split tap"
        }
    }
}

public enum GestureWords {
    public static func fingers(_ n: Int) -> String {
        switch n {
        case 1: return "one-finger"
        case 2: return "two-finger"
        case 3: return "three-finger"
        case 4: return "four-finger"
        case 5: return "five-finger"
        default: return "\(n)-finger"
        }
    }
    public static func taps(_ n: Int) -> String {
        switch n {
        case 1: return "tap"
        case 2: return "double-tap"
        case 3: return "triple-tap"
        case 4: return "quadruple-tap"
        default: return "\(n)-times tap"
        }
    }
    public static func capitalised(_ s: String) -> String {
        guard let first = s.first else { return s }
        return first.uppercased() + s.dropFirst()
    }
}

/// Collects contact groups and turns them into recognised gestures, counting repeated taps.
public struct GestureAccumulator {
    public var thresholds: GestureThresholds
    private var pendingTaps = 0
    private var pendingFingers = 0
    private var pendingEdge: ScreenEdge = .middle
    private var lastTapEnd: TimeInterval = 0

    public init(thresholds: GestureThresholds = GestureThresholds()) { self.thresholds = thresholds }

    public var hasPending: Bool { pendingTaps > 0 }

    /// When the app should call flush(now:) if nothing else happens.
    public var flushDeadline: TimeInterval? { hasPending ? lastTapEnd + thresholds.multiTapWindow : nil }

    /// Feed one finished contact group. Returns any gestures that are now complete.
    public mutating func feed(_ group: ContactGroup) -> [RecognizedGesture] {
        guard let shape = ContactClassifier.classify(group, thresholds: thresholds) else { return [] }
        var output: [RecognizedGesture] = []
        let withinWindow = hasPending && group.startTime - lastTapEnd <= thresholds.multiTapWindow

        switch shape {
        case let .tap(fingers, edge):
            if withinWindow && fingers == pendingFingers {
                pendingTaps += 1
            } else {
                if let flushed = takePending() { output.append(flushed) }
                pendingTaps = 1; pendingFingers = fingers; pendingEdge = edge
            }
            lastTapEnd = group.endTime
            return output
        case let .hold(fingers):
            if withinWindow && fingers == pendingFingers {
                let taps = pendingTaps + 1
                reset()
                return [RecognizedGesture(kind: .tapAndHold, fingers: fingers, taps: taps)]
            }
            if let flushed = takePending() { output.append(flushed) }
            output.append(RecognizedGesture(kind: .hold, fingers: fingers))
            return output
        default:
            if let flushed = takePending() { output.append(flushed) }
            switch shape {
            case let .swipe(fingers, direction): output.append(RecognizedGesture(kind: .swipe, fingers: fingers, direction: direction))
            case let .drag(fingers): output.append(RecognizedGesture(kind: .drag, fingers: fingers))
            case .scrub: output.append(RecognizedGesture(kind: .scrub, fingers: 2))
            case let .rotate(clockwise): output.append(RecognizedGesture(kind: .rotate, fingers: 2, clockwise: clockwise))
            case let .pinch(closing): output.append(RecognizedGesture(kind: .pinch, fingers: 2, closing: closing))
            case .splitTap: output.append(RecognizedGesture(kind: .splitTap, fingers: 2))
            default: break
            }
            return output
        }
    }

    /// Call when the multi-tap window has passed. Returns the finished tap gesture, if any.
    public mutating func flush(now: TimeInterval) -> RecognizedGesture? {
        guard hasPending, now - lastTapEnd >= thresholds.multiTapWindow else { return nil }
        return takePending()
    }

    private mutating func takePending() -> RecognizedGesture? {
        guard pendingTaps > 0 else { return nil }
        let gesture = RecognizedGesture(kind: .tap, fingers: pendingFingers, taps: pendingTaps, edge: pendingFingers == 4 ? pendingEdge : nil)
        reset()
        return gesture
    }

    private mutating func reset() { pendingTaps = 0; pendingFingers = 0; pendingEdge = .middle }
}
