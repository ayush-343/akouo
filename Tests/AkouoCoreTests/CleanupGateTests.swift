import Foundation
import Testing
@testable import AkouoCore

@Suite("CleanupGateTests")
struct CleanupGateTests {
    @Test func gateSkipsPlainText() {
        #expect(!CleanupGate.needsModel("See you tomorrow at noon."))
        #expect(!CleanupGate.needsModel("Send the report to Priya by Friday."))
        #expect(!CleanupGate.needsModel("The meeting moved to three o'clock."))
        #expect(!CleanupGate.needsModel("Thanks for the quick reply."))
    }

    @Test func gateCatchesCorrection() {
        #expect(CleanupGate.needsModel("Meet at 2, actually 3."))
        #expect(CleanupGate.needsModel("Book a table for four scratch that five"))
        #expect(CleanupGate.needsModel("The budget is ten thousand make that twelve thousand"))
    }

    @Test func gateCatchesList() {
        #expect(CleanupGate.needsModel("Bring tents, food, water and rope."))
        #expect(CleanupGate.needsModel("I need to buy first eggs second milk third bread"))
        #expect(CleanupGate.needsModel("the agenda is number one budget number two hiring"))
        #expect(CleanupGate.needsModel("ingredients are one flour two sugar three butter"))
    }

    @Test func gateCatchesQuote() {
        #expect(CleanupGate.needsModel("Type yes in the box."))
        #expect(CleanupGate.needsModel("she said I will be there at noon"))
        #expect(CleanupGate.needsModel("the sign says no parking after six"))
    }

    @Test func gateCatchesFillers() {
        #expect(CleanupGate.needsModel("Um, I think we should go."))
        #expect(CleanupGate.needsModel("The report is uh almost done."))
    }

    @Test func gateClassifiesThreeWayFastPaths() {
        #expect(CleanupGate.classify("See you tomorrow at noon.") == .skip)
        #expect(CleanupGate.classify("Um, the report is uh almost done.") == .fillersOnly)
        #expect(CleanupGate.classify("Um, meet me at three actually four.") == .needsModel)
        #expect(CleanupGate.classify("I need to buy first eggs second milk third bread") == .needsModel)
    }

    @Test func runawayRepetitionGuardRejectsLoopedOutputs() {
        let inp = "I need to buy first eggs second milk third bread"
        let looped = "I need to buy:\n- first eggs\n- second milk\n- third bread\nI need to buy first eggs, second milk, third bread."
        let clean = "I need to buy:\n1. eggs\n2. milk\n3. bread"
        #expect(QwenCleaner.hasRunawayRepetition(input: inp, output: looped) == true)
        #expect(QwenCleaner.hasRunawayRepetition(input: inp, output: clean) == false)
    }

    @Test func gateCatchesAllHandwrittenEdits() throws {
        struct HandwrittenCase: Decodable {
            let input: String
            let expected: String
            let skill: String
        }
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("shared/handwritten_cases.json"))
        let cases = try JSONDecoder().decode([HandwrittenCase].self, from: data)
        for c in cases where c.skill != "same" {
            #expect(CleanupGate.needsModel(c.input), Comment(rawValue: "Missed \(c.skill): \(c.input)"))
        }
    }
}
