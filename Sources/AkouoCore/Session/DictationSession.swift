import Foundation
import Combine

public enum SessionError: Error, Equatable {
    case micUnavailable, noSpeech, transcriptionFailed, cantTypeHere, noSelection, rewriteFailed
}

public enum SessionPhase: Equatable {
    case idle, recording(handsFree: Bool), processing, finished(String), failed(SessionError)
}

@MainActor public final class DictationSession: ObservableObject {
    @Published public private(set) var phase: SessionPhase = .idle
    @Published public private(set) var livePreview: String = ""
    @Published public private(set) var isVoiceEditing: Bool = false
    public var onSaveAudio: (([Float]) -> Void)?

    private let audio: AudioCapturing
    private let transcriber: Transcriber
    private let cleaner: Cleaner
    private let inserter: TextInserting
    private let rewriter: TextRewriting?
    private let selectionReader: SelectionReading?
    private let cleanerTimeout: Duration
    private let rewriteTimeout: Duration
    private let livePreviewEnabled: @Sendable () -> Bool
    private let previewInterval: Duration
    private var previewTask: Task<Void, Never>?
    private var pendingSelection: String?
    private var isArmingVoiceEdit = false
    private var voiceEditArmCancelled = false

    public init(
        audio: AudioCapturing,
        transcriber: Transcriber,
        cleaner: Cleaner,
        inserter: TextInserting,
        rewriter: TextRewriting? = nil,
        selectionReader: SelectionReading? = nil,
        cleanerTimeout: Duration = .milliseconds(6000),
        rewriteTimeout: Duration = .milliseconds(12000),
        livePreviewEnabled: @escaping @Sendable () -> Bool = { false },
        previewInterval: Duration = .milliseconds(700)
    ) {
        self.audio = audio
        self.transcriber = transcriber
        self.cleaner = cleaner
        self.inserter = inserter
        self.rewriter = rewriter
        self.selectionReader = selectionReader
        self.cleanerTimeout = cleanerTimeout
        self.rewriteTimeout = rewriteTimeout
        self.livePreviewEnabled = livePreviewEnabled
        self.previewInterval = previewInterval
    }

    public func handle(_ action: HotkeyAction) async {
        if phase == .processing { return }
        if isVoiceEditing {
            await handleVoiceEdit(action)
            return
        }
        switch action {
        case .arm:
            if case .recording = phase { return }
            do {
                try audio.start()
                livePreview = ""
                isVoiceEditing = false
                pendingSelection = nil
                phase = .recording(handsFree: false)
                startPreviewLoopIfEnabled()
            } catch {
                phase = .failed(.micUnavailable)
            }
        case .startHandsFree:
            if case .recording = phase { phase = .recording(handsFree: true) }
        case .discard, .cancel:
            if case .recording = phase {
                stopPreviewLoop()
                _ = audio.stop()
                phase = .idle
            }
        case .finish:
            if case .recording = phase { await process() }
        }
    }

    public func handleVoiceEdit(_ action: HotkeyAction) async {
        if phase == .processing { return }
        switch action {
        case .arm:
            if case .recording = phase { return }
            if isArmingVoiceEdit { return }
            isArmingVoiceEdit = true
            voiceEditArmCancelled = false
            let selection: String?
            if let selectionReader {
                selection = await selectionReader.readSelection()
            } else {
                selection = nil
            }
            isArmingVoiceEdit = false
            if voiceEditArmCancelled {
                voiceEditArmCancelled = false
                isVoiceEditing = false
                pendingSelection = nil
                phase = .idle
                return
            }
            guard let selection else {
                isVoiceEditing = false
                pendingSelection = nil
                phase = .failed(.noSelection)
                return
            }
            do {
                try audio.start()
                livePreview = ""
                pendingSelection = selection
                isVoiceEditing = true
                phase = .recording(handsFree: false)
                startPreviewLoopIfEnabled()
            } catch {
                pendingSelection = nil
                isVoiceEditing = false
                phase = .failed(.micUnavailable)
            }
        case .startHandsFree:
            if case .recording = phase { phase = .recording(handsFree: true) }
        case .discard, .cancel:
            if isArmingVoiceEdit {
                voiceEditArmCancelled = true
                return
            }
            if case .recording = phase {
                stopPreviewLoop()
                _ = audio.stop()
                pendingSelection = nil
                isVoiceEditing = false
                phase = .idle
            }
        case .finish:
            if isArmingVoiceEdit {
                voiceEditArmCancelled = true
                return
            }
            if case .recording = phase { await processVoiceEdit() }
        }
    }

    public func limitReached() async {
        if isVoiceEditing {
            await handleVoiceEdit(.finish)
        } else {
            await handle(.finish)
        }
    }

    private func startPreviewLoopIfEnabled() {
        stopPreviewLoop()
        guard livePreviewEnabled() else { return }
        let interval = previewInterval
        previewTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { break }
                guard case .recording = self.phase else { break }
                let captured = self.audio.snapshot()
                // Wait for at least 0.5 s of audio and cap rolling window to last 12 s.
                guard captured.count >= 8_000 else { continue }
                let window = captured.count > 192_000 ? Array(captured.suffix(192_000)) : captured
                guard SpeechDetector.containsSpeech(window) else { continue }
                if let partial = try? await self.transcriber.transcribe(window),
                   !Task.isCancelled,
                   case .recording = self.phase {
                    let trimmed = partial.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        self.livePreview = trimmed
                    }
                }
            }
        }
    }

    private func stopPreviewLoop() {
        previewTask?.cancel()
        previewTask = nil
        livePreview = ""
    }

    private func process() async {
        stopPreviewLoop()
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

    private func processVoiceEdit() async {
        stopPreviewLoop()
        let samples = audio.stop()
        let selection = pendingSelection
        pendingSelection = nil
        phase = .processing
        defer { isVoiceEditing = false }
        guard let selection, !selection.isEmpty else { phase = .failed(.noSelection); return }
        guard SpeechDetector.containsSpeech(samples) else { phase = .failed(.noSpeech); return }
        let instruction: String
        do { instruction = try await transcriber.transcribe(samples) } catch { phase = .failed(.transcriptionFailed); return }
        guard let rewriter, let rewritten = await rewriteWithTimeout(selection: selection, instruction: instruction, rewriter: rewriter) else {
            phase = .failed(.rewriteFailed)
            return
        }
        switch await inserter.insert(rewritten) {
        case .pasted: phase = .finished(rewritten)
        case .blockedSecureInput: phase = .failed(.cantTypeHere)
        case .empty: phase = .failed(.rewriteFailed)
        }
    }

    private func clean(_ raw: String) async -> String {
        let cleaner = cleaner, timeout = cleanerTimeout
        let result = await withTaskGroup(of: String?.self) { group in
            group.addTask { await cleaner.clean(raw) }
            group.addTask { try? await Task.sleep(for: timeout); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        if let result { return result }
        // Deterministic safety net if the cleaner ever times out: strip fillers and normalize numbers.
        let stripped = await FillerCleaner().clean(raw)
        let candidate = stripped.isEmpty ? raw : stripped
        return SpokenNumberNormalizer.normalize(candidate)
    }

    private func rewriteWithTimeout(selection: String, instruction: String, rewriter: TextRewriting) async -> String? {
        let timeout = rewriteTimeout
        return await withTaskGroup(of: String?.self) { group in
            group.addTask { await rewriter.rewrite(selection: selection, instruction: instruction) }
            group.addTask { try? await Task.sleep(for: timeout); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
