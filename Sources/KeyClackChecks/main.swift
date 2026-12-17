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

// MARK: - Key events
check(keyCategory(forKeyCode: 49) == .space, "space")
check(keyCategory(forKeyCode: 36) == .enter, "return")
check(keyCategory(forKeyCode: 76) == .enter, "keypad enter")
check(keyCategory(forKeyCode: 51) == .backspace, "delete")
check(keyCategory(forKeyCode: 117) == .backspace, "forward delete")
check(keyCategory(forKeyCode: 0) == .generic, "A is generic")
check(!shouldPlay(KeyEvent(keyCode: 0, isDown: true, isAutorepeat: true)), "autorepeat down is silent")
check(shouldPlay(KeyEvent(keyCode: 0, isDown: true, isAutorepeat: false)), "normal down plays")
check(shouldPlay(KeyEvent(keyCode: 0, isDown: false, isAutorepeat: false)), "up plays")

// MARK: - Sound packs
let sample = try! loadManifest(data: Data(#"{"name":"T","down":["d1.caf","d2.caf"],"space":["s.caf"]}"#.utf8))
check(soundFiles(for: .space, isDown: true, in: sample) == ["s.caf"], "space uses its own sound")
check(soundFiles(for: .enter, isDown: true, in: sample) == ["d1.caf", "d2.caf"], "missing enter falls back to down")
check(soundFiles(for: .generic, isDown: false, in: sample) == [], "no up sounds -> silent key up")
let emptyEnter = try! loadManifest(data: Data(#"{"name":"T","down":["d.caf"],"enter":[],"up":["u.caf"]}"#.utf8))
check(soundFiles(for: .enter, isDown: true, in: emptyEnter) == ["d.caf"], "empty enter list falls back to down")
check(soundFiles(for: .space, isDown: false, in: emptyEnter) == ["u.caf"], "up sound used for every key")
do { _ = try loadManifest(data: Data(#"{"name":"T","down":[]}"#.utf8)); check(false, "empty down throws") }
catch { check(error as? PackError == .noDownSounds, "empty down throws noDownSounds") }
do { _ = try loadManifest(data: Data("not json".utf8)); check(false, "bad json throws") }
catch { check(true, "bad json throws") }
var rng = SystemRandomNumberGenerator()
check(pickFile([], using: &rng) == nil, "pick from empty is nil")
check(pickFile(["a"], using: &rng) == "a", "pick from one")
check(Set((0..<200).compactMap { _ in pickFile(["a", "b"], using: &rng) }) == ["a", "b"], "pick varies")
check(resolveStyle(saved: "Gone", available: ["Clicky", "Thocky"]) == "Clicky", "missing style falls back to first")
check(resolveStyle(saved: "Thocky", available: ["Clicky", "Thocky"]) == "Thocky", "saved style kept")
check(resolveStyle(saved: nil, available: []) == nil, "no styles -> nil")
check(clampVolume(-1) == 0, "volume clamps low")
check(clampVolume(2) == 1, "volume clamps high")
check(clampVolume(0.5) == 0.5, "volume passes through")
var pool = PlayerPool(size: 3)
check((0..<5).map { _ in pool.next() } == [0, 1, 2, 0, 1], "pool is round-robin")

// MARK: - Idle audio shutdown
var idle = IdleTracker(timeout: 10)
check(idle.isIdle(at: 0), "idle before any key press")
idle.noteActivity(at: 100)
check(!idle.isIdle(at: 100), "busy right after a key press")
check(!idle.isIdle(at: 109.9), "still busy just under the timeout")
check(idle.isIdle(at: 110), "idle once the timeout has passed")
idle.noteActivity(at: 115)
check(!idle.isIdle(at: 120), "a new key press resets the timer")

// MARK: - Style fallback order
check(stylesToTry(preferred: "Smooth", available: ["Clicky", "Smooth", "Zed"]) == ["Smooth", "Clicky", "Zed"], "preferred style tried first, then the rest")
check(stylesToTry(preferred: "Gone", available: ["Clicky", "Smooth"]) == ["Clicky", "Smooth"], "missing preferred style is skipped")
check(stylesToTry(preferred: "", available: []) == [], "no styles, nothing to try")

// MARK: - Listener watchdog
check(listenerAction(wanted: true, isRunning: true, isHealthy: true) == .none, "healthy listener is left alone")
check(listenerAction(wanted: true, isRunning: true, isHealthy: false) == .rebuild, "listener switched off by macOS is rebuilt")
check(listenerAction(wanted: true, isRunning: false, isHealthy: false) == .start, "missing listener is started")
check(listenerAction(wanted: false, isRunning: true, isHealthy: true) == .none, "sounds off or no permission: watchdog does nothing")
check(listenerAction(wanted: false, isRunning: false, isHealthy: false) == .none, "sounds off and stopped: nothing to do")

// MARK: - Credits matching
let fakeCredits = """
- **Clicky:** down1.caf up1.caf space.caf
- **Other:** down2.caf
"""
check(isCredited(file: "down1.caf", style: "Clicky", credits: fakeCredits), "credited file in its own pack line")
check(!isCredited(file: "down2.caf", style: "Clicky", credits: fakeCredits), "credit on another pack's line doesn't count")
check(!isCredited(file: "p1.caf", style: "Clicky", credits: fakeCredits), "partial name inside another file doesn't count")
check(!isCredited(file: "down1.caf", style: "Missing", credits: fakeCredits), "pack with no credits line fails")

// MARK: - Audio format conversion
checkAudioConversion()

// MARK: - Bundled sound packs
let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
checkBundledPacks(root: repoRoot.appendingPathComponent("Sounds"))

// MARK: - Report
for f in failures { print("FAIL: \(f)") }
print("\(passed) passed, \(failures.count) failed")
exit(failures.isEmpty ? 0 : 1)
