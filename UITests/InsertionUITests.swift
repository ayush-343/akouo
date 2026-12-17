import XCTest
import AppKit
import AkouoCore

final class InsertionUITests: XCTestCase {
    @MainActor func testInsertsIntoFocusedField() async throws {
        let app = XCUIApplication()
        app.launch()
        let field = app.textViews["target"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))

        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let fixtures = root.appendingPathComponent("Tests/Fixtures/audio")
        let reference = try String(contentsOf: fixtures.appendingPathComponent("meeting-moved.txt"), encoding: .utf8)
        let samples = try WAVReader.read(fixtures.appendingPathComponent("meeting-moved.wav"))

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("original clipboard", forType: .string)

        let transcriber = try await ParakeetTranscriber.load { _ in }
        let session = DictationSession(audio: FileAudioSource(samples: samples), transcriber: transcriber,
                                       cleaner: FillerCleaner(),
                                       inserter: TextInserter(pasteboard: SystemPasteboard(), keys: SystemKeys(),
                                                              secure: SystemSecureInput()))
        await session.handle(.arm)
        await session.handle(.finish)
        guard case .finished = session.phase else { return XCTFail("session ended in \(session.phase)") }

        let value = field.value as? String ?? ""
        XCTAssertLessThanOrEqual(WER.rate(reference: reference, hypothesis: value), 0.10, "got: \(value)")
        XCTAssertEqual(NSPasteboard.general.string(forType: .string), "original clipboard")
    }
}
