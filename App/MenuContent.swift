import SwiftUI
import AkouoCore

struct MenuContent: View {
    @ObservedObject var controller: AppController

    var body: some View {
        Text(status)
        Divider()
        Button("Settings…") {}.disabled(true)
        Button("Quit Akouo") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var status: String {
        if let p = controller.loadingProgress { return "Loading model… \(Int(p * 100))%" }
        if !controller.tapActive { return "⚠︎ Accessibility permission needed" }
        switch controller.phase {
        case .recording: return "Listening…"
        case .processing: return "Transcribing…"
        default: return "Ready — hold Fn to dictate"
        }
    }
}
