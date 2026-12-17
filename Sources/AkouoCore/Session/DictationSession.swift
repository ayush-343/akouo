import Foundation
import Combine

public enum SessionError: Error, Equatable { case micUnavailable, noSpeech, transcriptionFailed, cantTypeHere }
public enum SessionPhase: Equatable {
    case idle, recording(handsFree: Bool), processing, finished(String), failed(SessionError)
}

@MainActor public final class DictationSession: ObservableObject {
    @Published public private(set) var phase: SessionPhase = .idle
    public var onSaveAudio: (([Float]) -> Void)?

    private let audio: AudioCapturing
    private let transcriber: Transcriber
    private let cleaner: Cleaner
    private let inserter: TextInserting
    private let cleanerTimeout: Duration

    public init(audio: AudioCapturing, transcriber: Transcriber, cleaner: Cleaner, inserter: TextInserting,
                cleanerTimeout: Duration = .milliseconds(2000)) {
        self.audio = audio
        self.transcriber = transcriber
        self.cleaner = cleaner
        self.inserter = inserter
        self.cleanerTimeout = cleanerTimeout
    }

    public func handle(_ action: HotkeyAction) async {
        if phase == .processing { return }
        switch action {
        case .arm:
            if case .recording = phase { return }
            do {
                try audio.start()
                phase = .recording(handsFree: false)
            } catch {
                phase = .failed(.micUnavailable)
            }
        case .startHandsFree:
            if case .recording = phase { phase = .recording(handsFree: true) }
        case .discard, .cancel:
            if case .recording = phase { _ = audio.stop(); phase = .idle }
        case .finish:
            if case .recording = phase { await process() }
        }
    }

    public func limitReached() async { await handle(.finish) }

    private func process() async {
        let samples = audio.stop()
        phase = .processing
        onSaveAudio?(samples)
        guard SpeechDetector.containsSpeech(samples) else { phase = .failed(.noSpeech); return }
        let raw: String
        do { raw = try await transcriber.transcribe(samples) } catch { phase = .failed(.transcriptionFailed); return }
        let text = await clean(raw)
        switch await inserter.insert(text) {
        case .pasted: phase = .finished(text)
        case .blockedSecureInput: phase = .failed(.cantTypeHere)
        case .empty: phase = .failed(.noSpeech)
        }
    }

    private func clean(_ raw: String) async -> String {
        let cleaner = cleaner, timeout = cleanerTimeout
        return await withTaskGroup(of: String?.self) { group in
            group.addTask { await cleaner.clean(raw) }
            group.addTask { try? await Task.sleep(for: timeout); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? raw
        }
    }
}
