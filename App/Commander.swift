// SPDX-License-Identifier: GPL-2.0-or-later
// Trackpad Commander and Game Controller Commander: detects trackpad and controller input inside Rotor Pal
// and runs the mapped Rotor Pal action. It cannot control other apps or VoiceOver.

import GameController
import RotorPalCore
import SwiftUI
import UIKit

enum AppTab: String, CaseIterable {
    case trainer, quick, backup, voices, about
    var title: String {
        switch self {
        case .trainer: return "Trainer"
        case .quick: return "Quick"
        case .backup: return "My Setup"
        case .voices: return "Voices"
        case .about: return "About"
        }
    }
}

@MainActor
final class Commander: ObservableObject {
    static let shared = Commander()

    @Published var settings: CommanderSettings { didSet { save() } }
    @Published var selectedTab: AppTab = .trainer
    /// Trainer mode names each gesture and doesn't run its action.
    @Published var trainerMode = false
    @Published private(set) var lastInput: String = "Nothing yet."
    @Published private(set) var controllerNames: [String] = []
    @Published private(set) var pointerConnected = false

    weak var voiceLab: VoiceLab?
    weak var shortcutStore: ShortcutStore?

    private var cursor: NSObject?
    private var stickActive = false
    private var dpadActive = false

    private init() {
        if let data = UserDefaults.standard.data(forKey: "commanderSettings"),
           let s = try? JSONDecoder().decode(CommanderSettings.self, from: data) {
            settings = s
        } else {
            settings = CommanderSettings()
        }
        refreshControllers()
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshControllers() }
            }
        }
        NotificationCenter.default.addObserver(forName: .GCMouseDidConnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshControllers() }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(data, forKey: "commanderSettings") }
    }

    // MARK: Controllers

    func refreshControllers() {
        controllerNames = GCController.controllers().map { $0.vendorName ?? "Game controller" }
        pointerConnected = !GCMouse.mice().isEmpty
        guard settings.controllerEnabled else { return }
        for controller in GCController.controllers() { attach(controller) }
    }

    private func attach(_ controller: GCController) {
        guard let pad = controller.extendedGamepad else { return }
        pad.dpad.valueChangedHandler = { [weak self] _, x, y in
            Task { @MainActor in self?.dpad(x: x, y: y) }
        }
        pad.leftThumbstick.valueChangedHandler = { [weak self] _, x, y in
            Task { @MainActor in self?.stick(x: x, y: y) }
        }
        let buttons: [(GCControllerButtonInput?, CommanderInput)] = [
            (pad.buttonA, .controllerCross), (pad.buttonB, .controllerCircle),
            (pad.buttonX, .controllerSquare), (pad.buttonY, .controllerTriangle),
            (pad.leftShoulder, .controllerL1), (pad.rightShoulder, .controllerR1),
            (pad.leftTrigger, .controllerL2), (pad.rightTrigger, .controllerR2),
            (pad.buttonMenu, .controllerMenu), (pad.buttonOptions, .controllerOptions),
        ]
        for (button, input) in buttons {
            button?.pressedChangedHandler = { [weak self] _, _, pressed in
                guard pressed else { return }
                Task { @MainActor in self?.received(input) }
            }
        }
    }

    private func dpad(x: Float, y: Float) {
        guard let input = StickDirection.from(x: x, y: y, deadZone: 0.5) else { dpadActive = false; return }
        guard !dpadActive else { return }
        dpadActive = true
        let mapped: CommanderInput
        switch input {
        case .controllerStickUp: mapped = .controllerDpadUp
        case .controllerStickDown: mapped = .controllerDpadDown
        case .controllerStickLeft: mapped = .controllerDpadLeft
        default: mapped = .controllerDpadRight
        }
        received(mapped)
    }

    private func stick(x: Float, y: Float) {
        guard let input = StickDirection.from(x: x, y: y) else { stickActive = false; return }
        guard !stickActive else { return }
        stickActive = true
        received(input)
    }

    // MARK: Input handling

    func received(_ input: CommanderInput) {
        if input.isController && !settings.controllerEnabled { return }
        if input.isTrackpad && !settings.trackpadEnabled { return }
        lastInput = input.rawValue
        if input.isController { Haptics.shared.keyPress(isModifier: false) }
        if trainerMode {
            let action = settings[input]
            let suffix = action.kind == .none ? "" : " Mapped to: \(action.kind.rawValue)."
            Announcer.shared.say(input.rawValue + "." + suffix)
            return
        }
        perform(settings[input], source: input)
    }

    func perform(_ action: CommanderAction, source: CommanderInput?) {
        switch action.kind {
        case .none:
            break
        case .nextItem:
            moveCursor(forward: true)
        case .previousItem:
            moveCursor(forward: false)
        case .activate:
            activateCursor()
        case .back:
            goBack()
        case .nextTab:
            switchTab(offset: 1)
        case .previousTab:
            switchTab(offset: -1)
        case .playVoiceA:
            voiceLab?.speakA()
        case .playVoiceB:
            voiceLab?.speakB()
        case .runShortcut:
            guard let id = action.shortcutID, let s = shortcutStore?.shortcuts.first(where: { $0.id == id }),
                  let url = ShortcutLinks.runURL(name: s.name, input: s.input) else {
                Announcer.shared.say("That shortcut isn't in your list any more.")
                return
            }
            UIApplication.shared.open(url)
        case .playHaptic:
            guard let p = Haptics.shared.library.pattern(action.patternID) else {
                Announcer.shared.say("That haptic pattern isn't in your library any more.")
                return
            }
            Haptics.shared.play(pattern: p)
        }
    }

    // MARK: Navigation inside Rotor Pal

    func switchTab(offset: Int) {
        let all = AppTab.allCases
        let i = all.firstIndex(of: selectedTab) ?? 0
        let j = (i + offset + all.count) % all.count
        selectedTab = all[j]
        cursor = nil
        Announcer.shared.say("\(all[j].title) tab")
    }

    /// Collects the accessibility elements on screen in reading order.
    static func accessibilityElements() -> [NSObject] {
        guard let window = keyWindow() else { return [] }
        var out: [NSObject] = []
        collect(window, into: &out, depth: 0)
        return out
    }

    static func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
    }

    private static func collect(_ object: NSObject, into out: inout [NSObject], depth: Int) {
        guard depth < 60 else { return }
        if let view = object as? UIView {
            if view.isHidden || view.alpha < 0.01 || view.accessibilityElementsHidden { return }
        }
        if object.isAccessibilityElement {
            out.append(object)
            return
        }
        if let elements = object.accessibilityElements {
            for e in elements { if let o = e as? NSObject { collect(o, into: &out, depth: depth + 1) } }
            return
        }
        let count = object.accessibilityElementCount()
        if count != NSNotFound && count > 0 {
            for i in 0..<count { if let o = object.accessibilityElement(at: i) as? NSObject { collect(o, into: &out, depth: depth + 1) } }
            return
        }
        if let view = object as? UIView {
            for sub in view.subviews { collect(sub, into: &out, depth: depth + 1) }
        }
    }

    private func moveCursor(forward: Bool) {
        let elements = Self.accessibilityElements().filter { !(($0.accessibilityLabel ?? "").isEmpty) }
        guard !elements.isEmpty else { Announcer.shared.say("Nothing to move to."); return }
        var index: Int
        if let cursor, let i = elements.firstIndex(where: { $0 === cursor }) {
            index = i + (forward ? 1 : -1)
        } else {
            index = forward ? 0 : elements.count - 1
        }
        index = min(max(index, 0), elements.count - 1)
        cursor = elements[index]
        // Moves the VoiceOver cursor to the item, which also reads it.
        UIAccessibility.post(notification: .layoutChanged, argument: elements[index])
        if !UIAccessibility.isVoiceOverRunning {
            Announcer.shared.say(elements[index].accessibilityLabel ?? "")
        }
    }

    private func activateCursor() {
        guard let cursor else { moveCursor(forward: true); return }
        if !cursor.accessibilityActivate() {
            if let control = cursor as? UIControl { control.sendActions(for: .touchUpInside) }
            else { Announcer.shared.say("Can't activate that item.") }
        }
    }

    func goBack() {
        guard let root = Self.keyWindow()?.rootViewController else { return }
        // Dismiss a sheet first.
        if let presented = topPresented(from: root) {
            presented.dismiss(animated: true)
            cursor = nil
            return
        }
        if let nav = topNavigation(from: root), nav.viewControllers.count > 1 {
            nav.popViewController(animated: true)
            cursor = nil
            return
        }
        Announcer.shared.say("Nothing to go back to.")
    }

    private func topPresented(from vc: UIViewController) -> UIViewController? {
        if let p = vc.presentedViewController { return p }
        for child in vc.children { if let p = topPresented(from: child) { return p } }
        return nil
    }

    private func topNavigation(from vc: UIViewController) -> UINavigationController? {
        if let nav = vc as? UINavigationController {
            // Prefer the deepest navigation controller.
            for child in nav.viewControllers.reversed() { if let deeper = topNavigation(from: child), deeper !== nav, deeper.viewControllers.count > 1 { return deeper } }
            return nav
        }
        if let tab = vc as? UITabBarController, let selected = tab.selectedViewController { return topNavigation(from: selected) }
        for child in vc.children { if let n = topNavigation(from: child) { return n } }
        return nil
    }
}

// MARK: - Trackpad capture

/// A transparent view over the whole app that notices trackpad scrolls, clicks, pinches and rotations.
/// It never takes part in hit testing, so touches and VoiceOver work as before; gesture recognisers are
/// attached to the window and allowed to run alongside everything else.
final class TrackpadProbeView: UIView, UIGestureRecognizerDelegate {
    var onInput: ((CommanderInput) -> Void)?
    private var installed = false
    private var scrollReported = false
    private var recognizers: [UIGestureRecognizer] = []

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window, !installed else { return }
        installed = true

        let scroll = UIPanGestureRecognizer(target: self, action: #selector(handleScroll(_:)))
        scroll.allowedScrollTypesMask = .all
        // Don't react to finger pans on the screen; only to scroll events from a trackpad or mouse.
        scroll.allowedTouchTypes = []

        let click = UITapGestureRecognizer(target: self, action: #selector(handleClick(_:)))
        click.buttonMaskRequired = .primary
        click.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]

        let secondary = UITapGestureRecognizer(target: self, action: #selector(handleSecondary(_:)))
        secondary.buttonMaskRequired = .secondary
        secondary.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        let rotate = UIRotationGestureRecognizer(target: self, action: #selector(handleRotate(_:)))

        for r in [scroll, click, secondary, pinch, rotate] as [UIGestureRecognizer] {
            r.delegate = self
            r.cancelsTouchesInView = false
            window.addGestureRecognizer(r)
            recognizers.append(r)
        }
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    @objc private func handleScroll(_ g: UIPanGestureRecognizer) {
        switch g.state {
        case .began:
            scrollReported = false
        case .changed, .ended:
            guard !scrollReported else { return }
            let t = g.translation(in: g.view)
            if let input = ScrollDirection.from(translationX: Double(t.x), translationY: Double(t.y)) {
                scrollReported = true
                onInput?(input)
            }
        default:
            break
        }
    }

    @objc private func handleClick(_ g: UITapGestureRecognizer) { if g.state == .ended { onInput?(.trackpadClick) } }
    @objc private func handleSecondary(_ g: UITapGestureRecognizer) { if g.state == .ended { onInput?(.trackpadSecondaryClick) } }

    @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
        guard g.state == .ended else { return }
        if let input = PinchRotation.pinch(scale: Double(g.scale)) { onInput?(input) }
    }

    @objc private func handleRotate(_ g: UIRotationGestureRecognizer) {
        guard g.state == .ended else { return }
        if let input = PinchRotation.rotation(radians: Double(g.rotation)) { onInput?(input) }
    }
}

struct TrackpadProbe: UIViewRepresentable {
    var onInput: (CommanderInput) -> Void
    func makeUIView(context: Context) -> TrackpadProbeView {
        let v = TrackpadProbeView()
        v.isAccessibilityElement = false
        v.accessibilityElementsHidden = true
        return v
    }
    func updateUIView(_ v: TrackpadProbeView, context: Context) { v.onInput = onInput }
}
