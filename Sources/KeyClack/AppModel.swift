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
