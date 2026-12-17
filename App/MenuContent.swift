import SwiftUI
import AkouoCore

struct MenuContent: View {
    @ObservedObject var controller: AppController

    var body: some View {
        Text(status)
        if controller.permissions.needsOnboarding {
            Button("Permissions needed…") { controller.showOnboarding() }
        }
        if let latest = controller.history.latest {
            Divider()
            Button("Copy Last Dictation") {
                controller.copyHistoryItem(latest)
            }
            Menu("Recent Dictations") {
                ForEach(controller.history.items) { item in
                    Button(item.preview()) {
                        controller.copyHistoryItem(item)
                    }
                }
                Divider()
                Button("Clear History") {
                    controller.clearHistory()
                }
            }
        }
        Divider()
        Button("Settings…") { controller.showSettings() }
        if let updater = controller.updater {
            Button("Check for Updates…") { updater.checkForUpdates(nil) }
        }
        Button("About Akouo") { controller.showAbout() }
        Button("Quit Akouo") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var status: String {
        if controller.modelState == .loading { return "Loading model…" }
        if case .failed = controller.modelState { return "⚠︎ Model failed to load" }
        if !controller.tapActive { return "⚠︎ Accessibility permission needed" }
        switch controller.phase {
        case .recording(let handsFree):
            return handsFree ? "Listening (hands-free)…" : "Listening…"
        case .processing:
            return "Transcribing…"
        default:
            return "Ready — hold \(controller.settings.trigger.displayName) to dictate"
        }
    }
}

extension TriggerKey {
    var displayName: String {
        switch self {
        case .fn: "Fn"
        case .rightOption: "Right Option"
        case .rightCommand: "Right Command"
        }
    }
}
