import SwiftUI
import AppKit
import AkouoCore

@MainActor final class IndicatorPanel {
    weak var controller: AppController?
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?

    func update(for phase: SessionPhase) {
        hideTask?.cancel()
        switch phase {
        case .recording, .processing:
            show()
        case .failed:
            show()
            hideTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1500))
                if !Task.isCancelled { self?.hide() }
            }
        case .idle, .finished:
            hide()
        }
    }

    private func show() {
        guard let controller else { return }
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 240, height: 40),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .statusBar
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.ignoresMouseEvents = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            p.contentView = NSHostingView(rootView: IndicatorView(controller: controller))
            panel = p
        }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let frame = screen?.frame, let panel {
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 80))
        }
        panel?.orderFrontRegardless()
    }

    private func hide() { panel?.orderOut(nil) }
}

private struct IndicatorView: View {
    @ObservedObject var controller: AppController
    @State private var start = Date()

    var body: some View {
        HStack(spacing: 10) {
            switch controller.phase {
            case .recording:
                Circle().fill(.red).frame(width: 10, height: 10)
                TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { ctx in
                    HStack(spacing: 3) {
                        ForEach(0..<8, id: \.self) { i in
                            let v = CGFloat(min(1, controller.level * 4)) * (0.5 + 0.5 * abs(sin(ctx.date.timeIntervalSinceReferenceDate * 6 + Double(i))))
                            Capsule().fill(.white).frame(width: 3, height: 4 + 18 * v)
                        }
                    }.frame(height: 24)
                    Text(elapsed(ctx.date)).monospacedDigit().foregroundStyle(.white)
                }
            case .processing:
                Text("…").foregroundStyle(.white)
            case .failed(let error):
                Text(message(error)).foregroundStyle(.white)
            default:
                EmptyView()
            }
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Capsule().fill(.black.opacity(0.85)))
        .frame(width: 240, height: 40)
        .onChange(of: controller.phase) { _, new in if case .recording = new { start = Date() } }
    }

    private func elapsed(_ now: Date) -> String {
        let s = Int(now.timeIntervalSince(start))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func message(_ e: SessionError) -> String {
        switch e {
        case .noSpeech: "Didn't catch that"
        case .cantTypeHere: "Can't type here — text copied"
        case .micUnavailable: "Mic unavailable"
        case .transcriptionFailed: "Transcription failed"
        }
    }
}
