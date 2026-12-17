// Connects the pieces: key listener → sound engine, plus permission state.
import AppKit
import CoreGraphics
import KeyClackCore
import ServiceManagement

@MainActor
final class AppModel: ObservableObject {
    /// Whether macOS has granted Input Monitoring (needed to hear key presses).
    @Published private(set) var hasPermission = CGPreflightListenEventAccess()
    /// Style names = folder names inside the app's Resources/Sounds.
    let availableStyles: [String]
    @Published private(set) var loadedStyle: String?

    // Settings, saved in UserDefaults (like localStorage). Nothing else is stored.
    @Published var enabled: Bool {
        didSet { defaults.set(enabled, forKey: "enabled"); applyEnabled() }
    }
    @Published var volume: Double {
        didSet { defaults.set(volume, forKey: "volume"); engine.volume = clampVolume(volume) }
    }
    @Published var style: String {
        didSet { defaults.set(style, forKey: "style"); loadStyle(style) }
    }
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    private let defaults = UserDefaults.standard

    private let soundsRoot: URL?
    private let engine = SoundEngine()
    private lazy var listener = KeyListener { [weak self] e in self?.handle(e) }
    private var wakeObservers: [NSObjectProtocol] = []
    private var watchdog: Timer?

    init() {
        let root = Bundle.main.resourceURL?.appendingPathComponent("Sounds")
        soundsRoot = root
        let styles = Self.listStyles(in: root)
        availableStyles = styles
        let d = UserDefaults.standard
        enabled = d.object(forKey: "enabled") as? Bool ?? true
        volume = d.object(forKey: "volume") as? Double ?? 0.7
        style = resolveStyle(saved: d.string(forKey: "style"), available: styles) ?? ""
        // (didSet doesn't run during init, so apply the saved values by hand.)
        engine.volume = clampVolume(volume)
        loadStyle(style)
        applyEnabled()
        observeWake()
        startWatchdog()
    }

    // MARK: - Surviving sleep (closing the lid)

    /// When the Mac wakes, its screen turns on or it is unlocked, macOS may have
    /// killed our key listener and reset the speakers. Rebuild both, like a relaunch.
    private func observeWake() {
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            wakeObservers.append(ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.recoverSoon() }
            })
        }
        // Posted by macOS when you unlock the screen (the lock screen can switch listeners off).
        wakeObservers.append(DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.recoverSoon() }
        })
    }

    /// Waits a moment for the audio hardware to come back, then rebuilds.
    /// Several wake notifications arrive together; the timer merges them into one rebuild.
    private var recoverTimer: Timer?
    private func recoverSoon() {
        recoverTimer?.invalidate()
        let t = Timer(timeInterval: 1.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.recover() }
        }
        RunLoop.main.add(t, forMode: .common)
        recoverTimer = t
    }

    private func recover() {
        recoverTimer = nil
        engine.rebuild()
        hasPermission = CGPreflightListenEventAccess()
        if hasPermission && enabled { listener.restart() }
    }

    /// Every 5 seconds, checks the listener is still on (a cheap check) and fixes it if not.
    private func startWatchdog() {
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkListener() }
        }
        t.tolerance = 2 // let macOS batch wake-ups to save energy
        RunLoop.main.add(t, forMode: .common)
        watchdog = t
    }

    private func checkListener() {
        switch listenerAction(wanted: enabled && hasPermission,
                              isRunning: listener.isRunning, isHealthy: listener.isHealthy) {
        case .none: break
        case .start: _ = listener.start()
        case .rebuild: listener.restart()
        }
    }

    /// Re-checks permission and starts listening if we now can (called when the menu opens).
    func refresh() {
        let hadPermission = hasPermission
        hasPermission = CGPreflightListenEventAccess()
        launchAtLogin = SMAppService.mainApp.status == .enabled
        guard hasPermission && enabled else { return }
        // A tap made before permission was revoked and re-granted stays dead: rebuild it.
        if listener.isRunning && (!hadPermission || !listener.isHealthy) { listener.stop() }
        _ = listener.start()
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            // Keep the toggle truthful: it shows whatever macOS actually did.
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Off means fully off: stop listening to keys and pause audio.
    private func applyEnabled() {
        engine.setActive(enabled)
        if enabled { refresh() } else { listener.stop() }
    }

    /// Shows macOS's permission prompt and opens the Input Monitoring settings pane.
    func requestPermission() {
        _ = CGRequestListenEventAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Loads the chosen style; if it is broken, falls back to the next one that works.
    private func loadStyle(_ style: String) {
        if let root = soundsRoot {
            for candidate in stylesToTry(preferred: style, available: availableStyles) {
                if (try? engine.load(packFolder: root.appendingPathComponent(candidate))) != nil {
                    loadedStyle = candidate
                    return
                }
            }
        }
        engine.unload()
        loadedStyle = nil
    }

    private func handle(_ e: KeyEvent) {
        guard shouldPlay(e) else { return }
        engine.play(category: keyCategory(forKeyCode: e.keyCode), isDown: e.isDown)
    }

    private static func listStyles(in root: URL?) -> [String] {
        guard let root,
              let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return [] }
        return names.filter { name in
            var isDir: ObjCBool = false
            let path = root.appendingPathComponent(name).path
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
        }.sorted()
    }
}
