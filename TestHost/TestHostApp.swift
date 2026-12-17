import AppKit

final class HostDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    func applicationDidFinishLaunching(_ notification: Notification) {
        let scroll = NSTextView.scrollableTextView()
        let textView = scroll.documentView as! NSTextView
        textView.setAccessibilityIdentifier("target")
        window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 480, height: 240),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Akouo Test Host"
        window.contentView = scroll
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(textView)
        NSApp.activate(ignoringOtherApps: true)
    }
}

@main enum TestHostMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = HostDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}
