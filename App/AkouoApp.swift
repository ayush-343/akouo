import SwiftUI
import AkouoCore

@main
struct AkouoApp: App {
    @StateObject private var controller = AppController()

    var body: some Scene {
        MenuBarExtra("Akouo", systemImage: controller.permissions.needsOnboarding ? "mic.slash" : "mic") {
            MenuContent(controller: controller)
        }
    }
}
