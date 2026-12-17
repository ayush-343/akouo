import Testing
@testable import AkouoCore

@Test func silenceIsNotSpeech() { #expect(!SpeechDetector.containsSpeech(Array(repeating: 0.001, count: 16_000))) }
@Test func toneIsSpeech() { #expect(SpeechDetector.containsSpeech(sine(freq: 300, amp: 0.2, rate: 16_000, seconds: 0.5))) }
