// The app's entry point: a menu-bar icon (no Dock icon, no window).
import SwiftUI

@main
struct KeyClackApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra("KeyClack", systemImage: "keyboard") {
            if !model.hasPermission {
                Button("Grant keyboard access…") { model.requestPermission() }
                Text("Then quit and reopen KeyClack.")
                Divider()
            }
            if model.loadedStyle == nil {
                Text("No sound pack found")
                Divider()
            }
            Button("Quit KeyClack") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
