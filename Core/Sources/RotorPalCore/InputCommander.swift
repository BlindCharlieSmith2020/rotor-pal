// SPDX-License-Identifier: GPL-2.0-or-later
// Trackpad Commander and Game Controller Commander: gestures from a trackpad or game controller,
// and the Rotor Pal actions they can be mapped to. Inside Rotor Pal only.

import Foundation

public enum CommanderInput: String, Codable, CaseIterable, Identifiable {
    // Trackpad
    case trackpadClick = "Trackpad: click"
    case trackpadSecondaryClick = "Trackpad: secondary click (two-finger click or Control-click)"
    case trackpadScrollUp = "Trackpad: two-finger scroll up"
    case trackpadScrollDown = "Trackpad: two-finger scroll down"
    case trackpadScrollLeft = "Trackpad: two-finger scroll left"
    case trackpadScrollRight = "Trackpad: two-finger scroll right"
    case trackpadPinchOut = "Trackpad: pinch open"
    case trackpadPinchIn = "Trackpad: pinch closed"
    case trackpadRotateClockwise = "Trackpad: rotate clockwise"
    case trackpadRotateAnticlockwise = "Trackpad: rotate anticlockwise"
    // Game controller
    case controllerDpadUp = "Controller: D-pad up"
    case controllerDpadDown = "Controller: D-pad down"
    case controllerDpadLeft = "Controller: D-pad left"
    case controllerDpadRight = "Controller: D-pad right"
    case controllerStickUp = "Controller: left stick up"
    case controllerStickDown = "Controller: left stick down"
    case controllerStickLeft = "Controller: left stick left"
    case controllerStickRight = "Controller: left stick right"
    case controllerCross = "Controller: Cross (A)"
    case controllerCircle = "Controller: Circle (B)"
    case controllerSquare = "Controller: Square (X)"
    case controllerTriangle = "Controller: Triangle (Y)"
    case controllerL1 = "Controller: L1 (left shoulder)"
    case controllerR1 = "Controller: R1 (right shoulder)"
    case controllerL2 = "Controller: L2 (left trigger)"
    case controllerR2 = "Controller: R2 (right trigger)"
    case controllerMenu = "Controller: Menu (Options)"
    case controllerOptions = "Controller: Create (Share)"

    public var id: String { rawValue }
    public var isTrackpad: Bool { rawValue.hasPrefix("Trackpad") }
    public var isController: Bool { rawValue.hasPrefix("Controller") }
    public static var trackpadInputs: [CommanderInput] { allCases.filter(\.isTrackpad) }
    public static var controllerInputs: [CommanderInput] { allCases.filter(\.isController) }
}

public enum CommanderActionKind: String, Codable, CaseIterable, Identifiable {
    case none = "Do nothing"
    case nextItem = "Next item"
    case previousItem = "Previous item"
    case activate = "Activate"
    case back = "Back"
    case nextTab = "Next tab"
    case previousTab = "Previous tab"
    case playVoiceA = "Play voice A"
    case playVoiceB = "Play voice B"
    case runShortcut = "Run one of my shortcuts"
    case playHaptic = "Play a haptic pattern"
    public var id: String { rawValue }
}

public struct CommanderAction: Codable, Equatable {
    public var kind: CommanderActionKind
    public var shortcutID: UUID?
    public var patternID: UUID?

    public init(_ kind: CommanderActionKind = .none, shortcutID: UUID? = nil, patternID: UUID? = nil) {
        self.kind = kind; self.shortcutID = shortcutID; self.patternID = patternID
    }
    enum CodingKeys: String, CodingKey { case kind, shortcutID, patternID }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        kind = c.value(.kind, .none); shortcutID = c.value(.shortcutID, nil as UUID?); patternID = c.value(.patternID, nil as UUID?)
    }
}

public struct CommanderSettings: Codable, Equatable {
    public var trackpadEnabled: Bool
    public var controllerEnabled: Bool
    /// Speak the name of each gesture as it happens, in trainer mode.
    public var trainerSpeaks: Bool
    public var mappings: [CommanderInput: CommanderAction]

    public init(trackpadEnabled: Bool = true, controllerEnabled: Bool = true, trainerSpeaks: Bool = true,
                mappings: [CommanderInput: CommanderAction] = CommanderSettings.defaultMappings) {
        self.trackpadEnabled = trackpadEnabled; self.controllerEnabled = controllerEnabled
        self.trainerSpeaks = trainerSpeaks; self.mappings = mappings
    }

    enum CodingKeys: String, CodingKey { case trackpadEnabled, controllerEnabled, trainerSpeaks, mappings }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        trackpadEnabled = c.value(.trackpadEnabled, true)
        controllerEnabled = c.value(.controllerEnabled, true)
        trainerSpeaks = c.value(.trainerSpeaks, true)
        let pairs = c.value(.mappings, [String: CommanderAction]())
        var out: [CommanderInput: CommanderAction] = [:]
        for (k, v) in pairs { if let i = CommanderInput(rawValue: k) { out[i] = v } }
        mappings = out
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(trackpadEnabled, forKey: .trackpadEnabled)
        try c.encode(controllerEnabled, forKey: .controllerEnabled)
        try c.encode(trainerSpeaks, forKey: .trainerSpeaks)
        var pairs: [String: CommanderAction] = [:]
        for (k, v) in mappings { pairs[k.rawValue] = v }
        try c.encode(pairs, forKey: .mappings)
    }

    public subscript(input: CommanderInput) -> CommanderAction {
        get { mappings[input] ?? CommanderAction() }
        set { mappings[input] = newValue }
    }

    /// Sensible starting point: D-pad and stick move between items, Cross activates, Circle goes back,
    /// shoulders switch tabs. Trackpad gestures are left unmapped so they don't surprise anyone.
    public static let defaultMappings: [CommanderInput: CommanderAction] = [
        .controllerDpadDown: CommanderAction(.nextItem),
        .controllerDpadRight: CommanderAction(.nextItem),
        .controllerDpadUp: CommanderAction(.previousItem),
        .controllerDpadLeft: CommanderAction(.previousItem),
        .controllerStickDown: CommanderAction(.nextItem),
        .controllerStickUp: CommanderAction(.previousItem),
        .controllerCross: CommanderAction(.activate),
        .controllerCircle: CommanderAction(.back),
        .controllerR1: CommanderAction(.nextTab),
        .controllerL1: CommanderAction(.previousTab),
    ]
}

/// Works out scroll direction from accumulated translation, using the natural-scrolling convention
/// of content following the fingers: fingers moving up give a negative y translation.
public enum ScrollDirection {
    public static func from(translationX x: Double, translationY y: Double, threshold: Double = 30) -> CommanderInput? {
        if abs(x) < threshold && abs(y) < threshold { return nil }
        if abs(y) >= abs(x) {
            return y < 0 ? .trackpadScrollUp : .trackpadScrollDown
        }
        return x < 0 ? .trackpadScrollLeft : .trackpadScrollRight
    }
}

public enum PinchRotation {
    public static func pinch(scale: Double, threshold: Double = 0.15) -> CommanderInput? {
        if scale >= 1 + threshold { return .trackpadPinchOut }
        if scale <= 1 - threshold { return .trackpadPinchIn }
        return nil
    }
    /// Positive rotation is clockwise on screen.
    public static func rotation(radians: Double, threshold: Double = 0.35) -> CommanderInput? {
        if radians >= threshold { return .trackpadRotateClockwise }
        if radians <= -threshold { return .trackpadRotateAnticlockwise }
        return nil
    }
}

public enum StickDirection {
    /// Converts a stick position (-1 to 1) to a direction once past the dead zone.
    public static func from(x: Float, y: Float, deadZone: Float = 0.6) -> CommanderInput? {
        if abs(x) < deadZone && abs(y) < deadZone { return nil }
        if abs(y) >= abs(x) { return y > 0 ? .controllerStickUp : .controllerStickDown }
        return x > 0 ? .controllerStickRight : .controllerStickLeft
    }
}
