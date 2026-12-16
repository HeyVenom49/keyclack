// KeyClackChecks — a tiny test runner.
// Run with: swift run KeyClackChecks   (exits 1 if anything fails)
import Foundation
import KeyClackCore

nonisolated(unsafe) var passed = 0
nonisolated(unsafe) var failures: [String] = []

/// Like `expect(cond).toBe(true)` in Jest: records a pass or a named failure.
func check(_ cond: Bool, _ name: String) {
    if cond { passed += 1 } else { failures.append(name) }
}

// MARK: - Key events (Task 1)
check(keyCategory(forKeyCode: 49) == .space, "space")
check(keyCategory(forKeyCode: 36) == .enter, "return")
check(keyCategory(forKeyCode: 76) == .enter, "keypad enter")
check(keyCategory(forKeyCode: 51) == .backspace, "delete")
check(keyCategory(forKeyCode: 117) == .backspace, "forward delete")
check(keyCategory(forKeyCode: 0) == .generic, "A is generic")
check(!shouldPlay(KeyEvent(keyCode: 0, isDown: true, isAutorepeat: true)), "autorepeat down is silent")
check(shouldPlay(KeyEvent(keyCode: 0, isDown: true, isAutorepeat: false)), "normal down plays")
check(shouldPlay(KeyEvent(keyCode: 0, isDown: false, isAutorepeat: false)), "up plays")

// MARK: - Report
for f in failures { print("FAIL: \(f)") }
print("\(passed) passed, \(failures.count) failed")
exit(failures.isEmpty ? 0 : 1)
