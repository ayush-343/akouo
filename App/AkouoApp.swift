import SwiftUI
import AkouoCore

@main
struct AkouoApp: App {
    var body: some Scene {
        MenuBarExtra("Akouo", systemImage: "mic") {
            Button("Quit Akouo") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
