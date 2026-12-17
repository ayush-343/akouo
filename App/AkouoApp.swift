import SwiftUI
import AkouoCore

@main
struct AkouoApp: App {
    @StateObject private var controller = AppController()

    var body: some Scene {
        MenuBarExtra("Akouo", systemImage: "mic") {
            MenuContent(controller: controller)
        }
    }
}
