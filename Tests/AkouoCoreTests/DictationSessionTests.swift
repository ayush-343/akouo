import Testing
import Foundation
@testable import AkouoCore

private let speech: [Float] = (0..<8000).map { 0.2 * sin(2 * .pi * 300 * Float($0) / 16_000) }
private let silence: [Float] = [Float](repeating: 0.0001, count: 8000)

private final class FakeAudio: AudioCapturing, @unchecked Sendable {
    var samples: [Float]; var startThrows: Bool; var startCount = 0
    init(samples: [Float], startThrows: Bool) { self.samples = samples; self.startThrows = startThrows }
    func start() throws { startCount += 1; if startThrows { throw AudioError.micUnavailable } }
    func stop() -> [Float] { samples }
    var level: Float { 0 }
}

private final class FakeTranscriber: Transcriber, @unchecked Sendable {
    struct Failure: Error {}
    let result: String; let throwsError: Bool; let gate: AsyncStream<Void>?
    private let lock = NSLock(); private var _calls = 0
    var calls: Int { lock.withLock { _calls } }
    init(result: String, throwsError: Bool, gate: AsyncStream<Void>? = nil) {
        self.result = result; self.throwsError = throwsError; self.gate = gate
    }
    func transcribe(_ samples: [Float]) async throws -> String {
        lock.withLock { _calls += 1 }
        if let gate { for await _ in gate { break } }
        if throwsError { throw Failure() }
        return result
    }
}

private struct SlowCleaner: Cleaner {
    let delay: Duration
    func clean(_ text: String) async -> String { try? await Task.sleep(for: delay); return text.uppercased() }
}

private final class FakeInserter: TextInserting, @unchecked Sendable {
    let result: InsertResult
    private let lock = NSLock(); private var _inserted: [String] = []
    var inserted: [String] { lock.withLock { _inserted } }
    init(result: InsertResult) { self.result = result }
    func insert(_ text: String) async -> InsertResult { lock.withLock { _inserted.append(text) }; return result }
}

@MainActor private struct Rig {
    let session: DictationSession; let audio: FakeAudio; let transcriber: FakeTranscriber; let inserter: FakeInserter
}

@MainActor private func makeSession(
    transcript: String = "Hello there.", samples: [Float] = speech, transcriberThrows: Bool = false,
    cleaner: Cleaner = FillerCleaner(), cleanerTimeout: Duration = .milliseconds(600),
    insertResult: InsertResult = .pasted, audioStartThrows: Bool = false, gate: AsyncStream<Void>? = nil
) -> Rig {
    let audio = FakeAudio(samples: samples, startThrows: audioStartThrows)
    let t = FakeTranscriber(result: transcript, throwsError: transcriberThrows, gate: gate)
    let i = FakeInserter(result: insertResult)
    return Rig(session: DictationSession(audio: audio, transcriber: t, cleaner: cleaner, inserter: i, cleanerTimeout: cleanerTimeout),
               audio: audio, transcriber: t, inserter: i)
}

@MainActor struct DictationSessionTests {
    @Test func happyPath() async {
        let r = makeSession(transcript: "Um, hello there."); let s = r.session
        await s.handle(.arm); await s.handle(.finish)
        #expect(s.phase == .finished("Hello there.")); #expect(r.inserter.inserted == ["Hello there."])
    }
    @Test func discardDoesNotTranscribe() async {
        let r = makeSession(); let s = r.session
        await s.handle(.arm); await s.handle(.discard)
        #expect(s.phase == .idle); #expect(r.transcriber.calls == 0)
    }
    @Test func silenceFailsNoSpeech() async {
        let r = makeSession(samples: silence); let s = r.session
        await s.handle(.arm); await s.handle(.finish)
        #expect(s.phase == .failed(.noSpeech)); #expect(r.inserter.inserted.isEmpty)
    }
    @Test func transcriberErrorFails() async {
        let s = makeSession(transcriberThrows: true).session
        await s.handle(.arm); await s.handle(.finish)
        #expect(s.phase == .failed(.transcriptionFailed))
    }
    @Test func slowCleanerFallsBackToRaw() async {
        let s = makeSession(transcript: "Hi.", cleaner: SlowCleaner(delay: .seconds(2)), cleanerTimeout: .milliseconds(50)).session
        await s.handle(.arm); await s.handle(.finish)
        #expect(s.phase == .finished("Hi."))
    }
    @Test func secureInputFails() async {
        let s = makeSession(insertResult: .blockedSecureInput).session
        await s.handle(.arm); await s.handle(.finish)
        #expect(s.phase == .failed(.cantTypeHere))
    }
    @Test func emptyInsertFailsNoSpeech() async {
        let s = makeSession(insertResult: .empty).session
        await s.handle(.arm); await s.handle(.finish)
        #expect(s.phase == .failed(.noSpeech))
    }
    @Test func armWhileProcessingIsIgnored() async {
        let (gate, cont) = AsyncStream<Void>.makeStream()
        let r = makeSession(gate: gate); let s = r.session
        await s.handle(.arm)
        let finishing = Task { await s.handle(.finish) }
        while s.phase != .processing || r.transcriber.calls == 0 { await Task.yield() }
        await s.handle(.arm)
        #expect(s.phase == .processing); #expect(r.audio.startCount == 1)
        cont.yield(); await finishing.value
        #expect(s.phase == .finished("Hello there."))
    }
    @Test func armWhileRecordingIsIgnored() async {
        let r = makeSession(); let s = r.session
        await s.handle(.arm); await s.handle(.arm)
        #expect(s.phase == .recording(handsFree: false)); #expect(r.audio.startCount == 1)
    }
    @Test func micUnavailable() async {
        let s = makeSession(audioStartThrows: true).session
        await s.handle(.arm)
        #expect(s.phase == .failed(.micUnavailable))
    }
    @Test func limitReachedProcesses() async {
        let s = makeSession(transcript: "Long.").session
        await s.handle(.arm); await s.limitReached()
        #expect(s.phase == .finished("Long."))
    }
}
