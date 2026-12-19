import Testing
@testable import AkouoCore

@Test func removesLeadingFiller() async { #expect(await FillerCleaner().clean("Um, can we move the meeting?") == "Can we move the meeting?") }
@Test func removesMidFiller() async { #expect(await FillerCleaner().clean("I think, uh, Tuesday works.") == "I think Tuesday works.") }
@Test func keepsWordsContainingFillers() async { #expect(await FillerCleaner().clean("The umbrella is under the erm-free hammock.") == "The umbrella is under the erm-free hammock.") }
@Test func capitalizesAfterSentenceStart() async { #expect(await FillerCleaner().clean("Done. Uh, next one.") == "Done. Next one.") }
@Test func onlyFillersBecomesEmpty() async { #expect(await FillerCleaner().clean("Um, uh.") == "") }
@Test func doesNotCapitalizeUntouchedText() async { #expect(await FillerCleaner().clean("iPhone sales are up.") == "iPhone sales are up.") }
@Test func removesRepeatedUhWithoutFlatteningNewlines() async {
    let input = "Hi, uh so I was thinking\n- uh milk\n- uh eggs"
    let cleaned = await FillerCleaner().clean(input)
    #expect(!cleaned.contains(" uh "))
    #expect(cleaned.contains("\n- milk\n- eggs"))
}
