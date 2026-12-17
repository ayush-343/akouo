import Testing
@testable import AkouoCore

@Test func vocabularyCanonicalCasing() {
    let entries = [
        VocabularyEntry(replacement: "SwiftUI"),
        VocabularyEntry(replacement: "macOS")
    ]
    let out = VocabularyReplacer.apply("I build swiftui apps for macos.", entries: entries)
    #expect(out == "I build SwiftUI apps for macOS.")
}

@Test func vocabularySpokenToWrittenMapping() {
    let entries = [
        VocabularyEntry(spoken: "a kuo", replacement: "Akouo"),
        VocabularyEntry(spoken: "cube ctl", replacement: "kubectl")
    ]
    let out = VocabularyReplacer.apply("Open A Kuo and run cube ctl get pods.", entries: entries)
    #expect(out == "Open Akouo and run kubectl get pods.")
}

@Test func vocabularyRespectsWordBoundaries() {
    let entries = [VocabularyEntry(spoken: "go", replacement: "Go")]
    let out = VocabularyReplacer.apply("Good morning, let's go write go code.", entries: entries)
    #expect(out == "Good morning, let's Go write Go code.")
}

@Test func vocabularyLongestMatchFirst() {
    let entries = [
        VocabularyEntry(spoken: "open ai", replacement: "OpenAI"),
        VocabularyEntry(spoken: "open ai api", replacement: "OpenAI API")
    ]
    let out = VocabularyReplacer.apply("Call the open ai api directly.", entries: entries)
    #expect(out == "Call the OpenAI API directly.")
}

@Test func vocabularyIgnoresEmptyAndHandlesSpecialCharacters() {
    let entries = [
        VocabularyEntry(spoken: "", replacement: "   "),
        VocabularyEntry(spoken: "c plus plus", replacement: "C++"),
        VocabularyEntry(spoken: "dollar sign", replacement: "$100")
    ]
    let out = VocabularyReplacer.apply("Use c plus plus for dollar sign.", entries: entries)
    #expect(out == "Use C++ for $100.")
}
