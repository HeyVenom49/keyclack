// The app's entry point: a menu-bar icon (no Dock icon, no window).
import SwiftUI

@main
struct KeyClackApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra("KeyClack", systemImage: model.enabled ? "keyboard" : "keyboard.badge.ellipsis") {
            MenuView(model: model)
        }
        .menuBarExtraStyle(.window) // a small panel, so the volume slider works
    }
}

/// The panel that opens from the menu-bar icon.
struct MenuView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !model.hasPermission {
                Button("Grant keyboard access…") { model.requestPermission() }
                Text("Allow KeyClack under Input Monitoring, then quit and reopen it.")
                    .font(.caption).foregroundStyle(.secondary)
                Divider()
            }

            Toggle("Sounds On", isOn: $model.enabled)

            HStack {
                Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                Slider(value: $model.volume, in: 0...1)
                Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
            }

            if model.availableStyles.isEmpty || model.loadedStyle == nil {
                Text("No sound pack found").foregroundStyle(.secondary)
            } else {
                Picker("Style", selection: $model.style) {
                    ForEach(model.availableStyles, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Toggle("Launch at Login", isOn: Binding(
                get: { model.launchAtLogin },
                set: { model.setLaunchAtLogin($0) }))

            Divider()
            Button("Quit KeyClack") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(14)
        .frame(width: 280)
        .onAppear { model.refresh() }
    }
}
