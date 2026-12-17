import Testing
@testable import AkouoCore

@Test func lostTapNeedsOnboarding() {
    #expect(PermissionState(microphone: .granted, accessibility: .granted, tapActive: false).needsOnboarding)
}
@Test func allGoodNoOnboarding() {
    #expect(!PermissionState(microphone: .granted, accessibility: .granted, tapActive: true).needsOnboarding)
}
