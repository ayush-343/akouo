import Testing
@testable import AkouoCore

@Test func werIdentical() { #expect(WER.rate(reference: "Hello, world.", hypothesis: "hello world") == 0) }
@Test func werOneSubstitution() { #expect(WER.rate(reference: "the cat sat down", hypothesis: "the bat sat down") == 0.25) }
