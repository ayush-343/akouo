import Testing
import Foundation
@testable import AkouoCore

@Test func settingsRoundTrip() {
    let d = UserDefaults(suiteName: #function)!
    var s = AppSettings(); s.trigger = .rightOption; s.keepAudio = true
    s.save(to: d)
    #expect(AppSettings.load(from: d) == s)
}
@Test func settingsDefaults() {
    let s = AppSettings.load(from: UserDefaults(suiteName: "empty-\(UUID())")!)
    #expect(s.trigger == .fn); #expect(s.keepAudio == false); #expect(s.cleanupEnabled)
}
