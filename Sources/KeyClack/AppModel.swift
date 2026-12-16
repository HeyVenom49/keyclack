// Connects the pieces: key listener → sound engine, plus permission state.
import AppKit
import CoreGraphics
import KeyClackCore

@MainActor
final class AppModel: ObservableObject {
    /// Whether macOS has granted Input Monitoring (needed to hear key presses).
    @Published private(set) var hasPermission = CGPreflightListenEventAccess()
    /// Style names = folder names inside the app's Resources/Sounds.
    let availableStyles: [String]
    @Published private(set) var loadedStyle: String?

    private let soundsRoot: URL?
    private let engine = SoundEngine()
    private lazy var listener = KeyListener { [weak self] e in self?.handle(e) }

    init() {
        let root = Bundle.main.resourceURL?.appendingPathComponent("Sounds")
        soundsRoot = root
        availableStyles = Self.listStyles(in: root)
        loadStyle(resolveStyle(saved: UserDefaults.standard.string(forKey: "style"), available: availableStyles))
        refresh()
    }

    /// Re-checks permission and starts listening if we now can (called when the menu opens).
    func refresh() {
        hasPermission = CGPreflightListenEventAccess()
        if hasPermission { _ = listener.start() }
    }

    /// Shows macOS's permission prompt and opens the Input Monitoring settings pane.
    func requestPermission() {
        _ = CGRequestListenEventAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    func loadStyle(_ style: String?) {
        guard let style, let root = soundsRoot else { loadedStyle = nil; return }
        do {
            try engine.load(packFolder: root.appendingPathComponent(style))
            loadedStyle = style
        } catch {
            loadedStyle = nil
        }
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
