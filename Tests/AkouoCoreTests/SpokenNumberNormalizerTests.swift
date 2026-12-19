import Testing
@testable import AkouoCore

@Suite("SpokenNumberNormalizerTests")
struct SpokenNumberNormalizerTests {
    @Test func normalizesTimesWithMeridiem() {
        #expect(SpokenNumberNormalizer.normalize("lunch around twelve thirty pm") == "lunch around 12:30 PM")
        #expect(SpokenNumberNormalizer.normalize("we'll go by twelve thirty p.m.") == "we'll go by 12:30 PM")
        #expect(SpokenNumberNormalizer.normalize("call me at nine oh five a.m.") == "call me at 9:05 AM")
        #expect(SpokenNumberNormalizer.normalize("meeting at seven pm") == "meeting at 7 PM")
        #expect(SpokenNumberNormalizer.normalize("starts at seven o'clock pm") == "starts at 7:00 PM")
    }

    @Test func normalizesContextualAndRelativeTimes() {
        #expect(SpokenNumberNormalizer.normalize("meet around twelve thirty tomorrow") == "meet around 12:30 tomorrow")
        #expect(SpokenNumberNormalizer.normalize("starts at seven o'clock") == "starts at 7:00")
        #expect(SpokenNumberNormalizer.normalize("see you at half past six") == "see you at 6:30")
        #expect(SpokenNumberNormalizer.normalize("call at quarter past three pm") == "call at 3:15 PM")
        #expect(SpokenNumberNormalizer.normalize("arrive by quarter to four") == "arrive by 3:45")
    }

    @Test func normalizesCurrencyPercentagesAndDates() {
        #expect(SpokenNumberNormalizer.normalize("it costs twenty five dollars") == "it costs $25")
        #expect(SpokenNumberNormalizer.normalize("total is ten dollars and fifty cents") == "total is $10.50")
        #expect(SpokenNumberNormalizer.normalize("up fifty percent this quarter") == "up 50% this quarter")
        #expect(SpokenNumberNormalizer.normalize("growth of two point five percent") == "growth of 2.5%")
        #expect(SpokenNumberNormalizer.normalize("due on March fifth") == "due on March 5")
        #expect(SpokenNumberNormalizer.normalize("on December twenty first") == "on December 21")
    }

    @Test func preservesOrdinaryProse() {
        let prose = "I was thinking that we can go to one place I had in mind for lunch tomorrow."
        #expect(SpokenNumberNormalizer.normalize(prose) == prose)
    }
}
