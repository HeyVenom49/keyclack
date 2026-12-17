// Listens for key presses anywhere on the Mac, using a *listen-only* event tap.
//
// Listen-only means macOS lets us observe key events but we can never change,
// block or inject keystrokes. We read exactly two numbers from each event —
// the key code and the "is this an auto-repeat" flag — and pass them on.
// Nothing is stored. Modifier keys (Shift, ⌘…) arrive as a different event
// type (flagsChanged) that we don't subscribe to, so they stay silent.
import CoreGraphics
import KeyClackCore

@MainActor
final class KeyListener {
    private let onEvent: (KeyEvent) -> Void
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    init(onEvent: @escaping (KeyEvent) -> Void) {
        self.onEvent = onEvent
    }

    var isRunning: Bool { tap != nil }

    /// False if the tap exists but macOS has switched it off (e.g. permission was revoked).
    var isHealthy: Bool {
        guard let tap else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    /// Starts listening. Returns false if macOS refuses (no Input Monitoring permission).
    func start() -> Bool {
        if tap != nil { return true }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
        // C callbacks can't capture variables, so we pass `self` as a raw pointer.
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                          options: .listenOnly, eventsOfInterest: mask,
                                          callback: keyTapCallback, userInfo: me) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        return true
    }

    /// Stops listening completely (used when sounds are turned off).
    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(tap)
        self.tap = nil
        self.source = nil
    }

    /// Throws away the current tap and makes a fresh one. A tap that lived through
    /// sleep or the lock screen can be dead even when it says it is on.
    @discardableResult
    func restart() -> Bool {
        stop()
        return start()
    }

    fileprivate func handle(_ kind: TapEventKind) {
        switch kind {
        case .disabled:
            // macOS switches a tap off if it is ever slow; switch it back on.
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .key(let e):
            onEvent(e)
        case .other:
            break
        }
    }
}

/// What the C callback hands to the main actor: only plain values.
fileprivate enum TapEventKind: Sendable {
    case key(KeyEvent), disabled, other
}

/// Called by macOS for every key event. Runs on the main run loop.
private func keyTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                            refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    let kind: TapEventKind
    switch type {
    case .keyDown, .keyUp:
        kind = .key(KeyEvent(
            keyCode: UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)),
            isDown: type == .keyDown,
            isAutorepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0))
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        kind = .disabled
    default:
        kind = .other
    }
    if let refcon {
        let listener = Unmanaged<KeyListener>.fromOpaque(refcon).takeUnretainedValue()
        MainActor.assumeIsolated { listener.handle(kind) }
    }
    // Listen-only: the event continues unchanged to the app you're typing in.
    return Unmanaged.passUnretained(event)
}
