import Testing
import Foundation
@testable import AkouoCore

private final class PreviewAudio: AudioCapturing, @unchecked Sendable {
    var samples: [Float]
    var level: Float = 0.2
    init(samples: [Float]) { self.samples = samples }
    func start() throws {}
    func stop() -> [Float] { samples }
    func snapshot() -> [Float] { samples }
}

private struct EchoTranscriber: Transcriber {
    let text: String
    func transcribe(_ samples: [Float]) async throws -> String { text }
}

private struct StubInserter: TextInserting {
    let onInsert: @Sendable (String) -> Void
    func insert(_ text: String) async -> InsertResult {
        onInsert(text)
        return .pasted
    }
}

private final class MockPasteboard: Pasteboarding, @unchecked Sendable {
    var changeCount = 0
    var current: String? = "original-clipboard"
    var restored = false

    func snapshot() -> PasteboardSnapshot {
        PasteboardSnapshot(items: current.map { [["public.utf8-plain-text": Data($0.utf8)]] } ?? [])
    }

    func restore(_ snapshot: PasteboardSnapshot) {
        restored = true
        if let data = snapshot.items.first?["public.utf8-plain-text"] {
            current = String(decoding: data, as: UTF8.self)
        }
    }

    func setString(_ string: String) {
        changeCount += 1
        current = string
    }

    func readString() -> String? { current }
}

private final class CopyKeys: KeyPosting, @unchecked Sendable {
    let pasteboard: MockPasteboard
    let copiedText: String?
    init(pasteboard: MockPasteboard, copiedText: String?) {
        self.pasteboard = pasteboard
        self.copiedText = copiedText
    }
    func postCommandV() {}
    func postCommandC() {
        if let copiedText {
            pasteboard.setString(copiedText)
        }
    }
}

private func speechWave(seconds: Double = 1.0) -> [Float] {
    let n = Int(seconds * 16_000)
    return (0..<n).map { Float(sin(Double($0) * 0.1)) * 0.3 }
}

@Test func ruleTextRewriterHandlesDeterministicCommands() async {
    let r = RuleTextRewriter()
    #expect(await r.rewrite(selection: "hello world", instruction: "make this uppercase") == "HELLO WORLD")
    #expect(await r.rewrite(selection: "HELLO WORLD", instruction: "lowercase please") == "hello world")
    #expect(await r.rewrite(selection: "hello world", instruction: "title case") == "Hello World")
    #expect(await r.rewrite(selection: "Buy milk. Walk dog. Call Mom.", instruction: "turn into bullet points") == "- Buy milk\n- Walk dog\n- Call Mom")
    #expect(await r.rewrite(selection: "um, send the report", instruction: "remove fillers") == "Send the report")
    #expect(await r.rewrite(selection: "hello", instruction: "translate to French") == nil)
}

@Test func selectionReaderCopiesSelectionAndRestoresClipboard() async {
    let pb = MockPasteboard()
    let keys = CopyKeys(pasteboard: pb, copiedText: "highlighted text")
    let reader = SelectionReader(pasteboard: pb, keys: keys, copyWait: .milliseconds(10))

    let selected = await reader.readSelection()
    #expect(selected == "highlighted text")
    #expect(pb.restored == true)
    #expect(pb.current == "original-clipboard")
}

@Test func selectionReaderReturnsNilWhenNothingSelected() async {
    let pb = MockPasteboard()
    let keys = CopyKeys(pasteboard: pb, copiedText: nil)
    let reader = SelectionReader(pasteboard: pb, keys: keys, copyWait: .milliseconds(10))

    let selected = await reader.readSelection()
    #expect(selected == nil)
    #expect(pb.current == "original-clipboard")
}

@MainActor @Test func livePreviewUpdatesDuringRecordingAndClearsOnFinish() async {
    let audio = PreviewAudio(samples: speechWave(seconds: 1.0))
    let session = DictationSession(
        audio: audio,
        transcriber: EchoTranscriber(text: "hello streaming world"),
        cleaner: PassthroughCleaner(),
        inserter: StubInserter { _ in },
        livePreviewEnabled: { true },
        previewInterval: .milliseconds(30)
    )

    await session.handle(.arm)
    try? await Task.sleep(for: .milliseconds(90))
    #expect(session.livePreview == "hello streaming world")

    await session.handle(.finish)
    #expect(session.livePreview.isEmpty)
    #expect(session.phase == .finished("hello streaming world"))
}

@MainActor @Test func voiceEditRewritesSelectedTextAndPastes() async {
    let pb = MockPasteboard()
    let keys = CopyKeys(pasteboard: pb, copiedText: "send the report tomorrow")
    let reader = SelectionReader(pasteboard: pb, keys: keys, copyWait: .milliseconds(5))
    let audio = PreviewAudio(samples: speechWave(seconds: 0.6))
    let box = ResultBox()

    let session = DictationSession(
        audio: audio,
        transcriber: EchoTranscriber(text: "make this uppercase"),
        cleaner: PassthroughCleaner(),
        inserter: StubInserter { box.value = $0 },
        rewriter: RuleTextRewriter(),
        selectionReader: reader
    )

    await session.handleVoiceEdit(.arm)
    #expect(session.isVoiceEditing == true)
    #expect(session.phase == .recording(handsFree: false))

    await session.handleVoiceEdit(.finish)
    #expect(session.isVoiceEditing == false)
    #expect(session.phase == .finished("SEND THE REPORT TOMORROW"))
    #expect(box.value == "SEND THE REPORT TOMORROW")
}

@MainActor @Test func voiceEditFailsCleanlyWithNoSelection() async {
    let pb = MockPasteboard()
    let keys = CopyKeys(pasteboard: pb, copiedText: nil)
    let reader = SelectionReader(pasteboard: pb, keys: keys, copyWait: .milliseconds(5))
    let audio = PreviewAudio(samples: speechWave(seconds: 0.6))

    let session = DictationSession(
        audio: audio,
        transcriber: EchoTranscriber(text: "make it shorter"),
        cleaner: PassthroughCleaner(),
        inserter: StubInserter { _ in },
        rewriter: RuleTextRewriter(),
        selectionReader: reader
    )

    await session.handleVoiceEdit(.arm)
    #expect(session.phase == .failed(.noSelection))
    #expect(session.isVoiceEditing == false)
}

private final class ResultBox: @unchecked Sendable {
    var value: String?
}
