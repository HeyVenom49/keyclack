// Key events: which kind of key was pressed, and whether it should make a sound.
//
// Privacy note: the only thing KeyClack ever learns about a key press is its
// numeric key code (e.g. 49 = Space) and whether it went down or up. It never
// sees characters, never stores anything, and uses the code only to pick a sound.

/// Kinds of keys that can have their own sound. Like a TS union type:
/// `type KeyCategory = "generic" | "space" | "enter" | "backspace"`.
public enum KeyCategory: Equatable, Sendable {
    case generic, space, enter, backspace
}

/// Maps a macOS virtual key code to a sound category.
/// Codes come from Apple's `kVK_*` constants (Carbon/HIToolbox Events.h).
public func keyCategory(forKeyCode code: UInt16) -> KeyCategory {
    switch code {
    case 49: return .space            // kVK_Space
    case 36, 76: return .enter        // kVK_Return, kVK_ANSI_KeypadEnter
    case 51, 117: return .backspace   // kVK_Delete (backspace), kVK_ForwardDelete
    default: return .generic
    }
}

/// One key press or release, reduced to just what we need.
public struct KeyEvent: Equatable, Sendable {
    public let keyCode: UInt16
    public let isDown: Bool
    /// True when macOS repeats a held-down key.
    public let isAutorepeat: Bool

    public init(keyCode: UInt16, isDown: Bool, isAutorepeat: Bool) {
        self.keyCode = keyCode
        self.isDown = isDown
        self.isAutorepeat = isAutorepeat
    }
}

/// A real keyboard clicks once when you hold a key, so repeats stay silent.
public func shouldPlay(_ e: KeyEvent) -> Bool {
    !(e.isDown && e.isAutorepeat)
}

/// What the listener watchdog should do.
public enum ListenerAction: Equatable, Sendable {
    case none, start, rebuild
}

/// Decides how to keep the key listener alive. `wanted` = sounds are on and
/// permission is granted. macOS can switch a listener off while the Mac sleeps
/// or sits at the lock screen, without telling us, so a dead one is rebuilt.
public func listenerAction(wanted: Bool, isRunning: Bool, isHealthy: Bool) -> ListenerAction {
    guard wanted else { return .none }
    if !isRunning { return .start }
    return isHealthy ? .none : .rebuild
}
