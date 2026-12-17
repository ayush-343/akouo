import SwiftUI
import AkouoCore

@MainActor final class AppController: ObservableObject {
    @Published private(set) var phase: SessionPhase = .idle
    @Published private(set) var tapActive = false
    @Published private(set) var loadingProgress: Double?

    private(set) var recorder: MicrophoneRecorder!
    private var session: DictationSession?
    private var monitor: HotkeyMonitor?
    private var gesture = HotkeyGesture()
    private var sessionObserver: Any?
    let indicator = IndicatorPanel()

    var level: Float { recorder?.level ?? 0 }

    init() {
        recorder = MicrophoneRecorder(onLimitReached: { [weak self] in
            Task { @MainActor in self?.limitReached() }
        })
        indicator.controller = self
        Task { await start() }
    }

    private func start() async {
        loadingProgress = 0
        do {
            let transcriber = try await ParakeetTranscriber.load { [weak self] p in
                Task { @MainActor in self?.loadingProgress = p }
            }
            await transcriber.warmUp()
            let inserter = TextInserter(pasteboard: SystemPasteboard(), keys: SystemKeys(), secure: SystemSecureInput())
            let session = DictationSession(audio: recorder, transcriber: transcriber,
                                           cleaner: FillerCleaner(), inserter: inserter)
            self.session = session
            sessionObserver = session.$phase.sink { [weak self] in self?.phaseChanged($0) }
        } catch {
            NSLog("Akouo: model load failed: \(error)")
        }
        loadingProgress = nil
        let monitor = HotkeyMonitor(trigger: .fn) { [weak self] event in
            Task { @MainActor in self?.route(event) }
        }
        tapActive = monitor.start()
        self.monitor = monitor
    }

    private func route(_ event: HotkeyEvent) {
        guard session != nil, let action = gesture.handle(event) else { return }
        Task { await session?.handle(action) }
    }

    private func limitReached() {
        Task { await session?.limitReached() }
    }

    private func phaseChanged(_ new: SessionPhase) {
        phase = new
        // Session left recording without a gesture action (limit, failure): resync the gesture.
        switch new {
        case .idle, .finished, .failed: gesture.reset()
        case .recording, .processing: break
        }
        indicator.update(for: new)
    }
}
