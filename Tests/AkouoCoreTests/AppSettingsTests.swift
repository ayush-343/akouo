import Testing
import Foundation
@testable import AkouoCore

@Test func settingsRoundTrip() {
    let d = UserDefaults(suiteName: #function)!
    var s = AppSettings()
    s.trigger = .rightOption
    s.voiceEditBetaEnabled = true
    s.voiceEditTrigger = .rightCommand
    s.keepAudio = true
    s.vocabulary = [VocabularyEntry(spoken: "a kuo", replacement: "Akouo")]
    s.asrModel = .parakeetV3
    s.appAwareFormatting = false
    s.appStyleOverrides = ["com.apple.mail": .chat]
    s.livePreviewEnabled = false
    s.hapticFeedbackEnabled = false
    s.hapticIntensity = 0.9
    s.save(to: d)
    #expect(AppSettings.load(from: d) == s)
}

@Test func settingsRoundTripsNilVoiceEditTrigger() {
    let d = UserDefaults(suiteName: #function)!
    var s = AppSettings()
    s.voiceEditTrigger = nil
    s.save(to: d)
    #expect(AppSettings.load(from: d).voiceEditTrigger == nil)
}

@Test func settingsDefaults() {
    let s = AppSettings.load(from: UserDefaults(suiteName: "empty-\(UUID())")!)
    #expect(s.trigger == .fn)
    #expect(s.voiceEditBetaEnabled == false)
    #expect(s.voiceEditTrigger == .rightOption)
    #expect(s.keepAudio == false)
    #expect(s.cleanupEnabled)
    #expect(s.vocabulary.isEmpty)
    #expect(s.asrModel == .parakeetV2)
    #expect(s.appAwareFormatting == true)
    #expect(s.appStyleOverrides.isEmpty)
    #expect(s.livePreviewEnabled == true)
    #expect(s.hapticFeedbackEnabled == true)
    #expect(s.hapticIntensity == 0.7)
}

@Test func settingsDecodesLegacyV01PayloadWithoutNewFields() {
    let d = UserDefaults(suiteName: "legacy-\(UUID())")!
    let legacyJSON = """
    {"trigger":"rightCommand","launchAtLogin":true,"cleanupEnabled":false,"keepAudio":true,"onboardingComplete":true}
    """.data(using: .utf8)!
    d.set(legacyJSON, forKey: "akouo.settings")

    let s = AppSettings.load(from: d)
    #expect(s.trigger == .rightCommand)
    #expect(s.voiceEditBetaEnabled == false)
    #expect(s.voiceEditTrigger == .rightOption)
    #expect(s.launchAtLogin == true)
    #expect(s.cleanupEnabled == false)
    #expect(s.keepAudio == true)
    #expect(s.onboardingComplete == true)
    #expect(s.vocabulary.isEmpty)
    #expect(s.asrModel == .parakeetV2)
    #expect(s.appAwareFormatting == true)
    #expect(s.appStyleOverrides.isEmpty)
    #expect(s.livePreviewEnabled == true)
    #expect(s.hapticFeedbackEnabled == true)
    #expect(s.hapticIntensity == 0.7)
}
