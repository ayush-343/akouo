import Testing
import Foundation
@testable import AkouoCore

@Test func historyRecordsNewestFirstAndCapsAtMaxItems() {
    var history = DictationHistory(maxItems: 3)
    history.record("First")
    history.record("Second")
    history.record("Third")
    history.record("Fourth")

    #expect(history.items.map(\.text) == ["Fourth", "Third", "Second"])
    #expect(history.latest?.text == "Fourth")
}

@Test func historyIgnoresEmptyAndDeduplicatesConsecutive() {
    var history = DictationHistory(maxItems: 5)
    history.record("   \n ")
    #expect(history.isEmpty)

    history.record("Hello world")
    history.record("Hello world")
    #expect(history.items.count == 1)
}

@Test func historyPreviewCollapsesNewlinesAndTruncates() {
    let item = DictationHistoryItem(text: "Line one\n\nLine two with a much longer sentence that exceeds the limit.")
    let p = item.preview(maxLength: 24)
    #expect(!p.contains("\n"))
    #expect(p.count == 24)
    #expect(p.hasSuffix("…"))
}

@Test func historyClearEmptiesItems() {
    var history = DictationHistory()
    history.record("Test")
    history.clear()
    #expect(history.isEmpty)
}
