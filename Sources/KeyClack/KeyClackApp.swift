// The app's entry point: a menu-bar icon (no Dock icon, no window).
import SwiftUI

@main
struct KeyClackApp: App {
    var body: some Scene {
        MenuBarExtra("KeyClack", systemImage: "keyboard") {
            Button("Quit KeyClack") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
