import Testing
@testable import AkouoCore

@Test func detectsChatCodeAndNaturalBundleIDs() {
    #expect(AppContextFormatter.style(forBundleID: "com.tinyspeck.slackmacgap") == .chat)
    #expect(AppContextFormatter.style(forBundleID: "com.apple.MobileSMS") == .chat)
    #expect(AppContextFormatter.style(forBundleID: "com.apple.Terminal") == .code)
    #expect(AppContextFormatter.style(forBundleID: "com.microsoft.VSCode") == .code)
    #expect(AppContextFormatter.style(forBundleID: "com.apple.mail") == .natural)
    #expect(AppContextFormatter.style(forBundleID: nil) == .natural)
}

@Test func respectsPerAppStyleOverrides() {
    let overrides = ["com.apple.mail": AppFormattingStyle.chat]
    #expect(AppContextFormatter.style(forBundleID: "com.apple.mail", overrides: overrides) == .chat)
}

@Test func chatAndCodeStripLoneTrailingPeriod() {
    #expect(AppContextFormatter.format("On my way.", style: .chat) == "On my way")
    #expect(AppContextFormatter.format("git status.", style: .code) == "git status")
    #expect(AppContextFormatter.format("On my way.", style: .natural) == "On my way.")
}

@Test func chatAndCodePreserveMultiSentenceListsQuestionsAndEllipses() {
    #expect(AppContextFormatter.format("Are you free?", style: .chat) == "Are you free?")
    #expect(AppContextFormatter.format("Awesome!", style: .chat) == "Awesome!")
    #expect(AppContextFormatter.format("Wait...", style: .chat) == "Wait...")
    #expect(AppContextFormatter.format("Shipped to the U.S.", style: .chat) == "Shipped to the U.S.")
    #expect(AppContextFormatter.format("She earned a Ph.D.", style: .chat) == "She earned a Ph.D.")
    #expect(AppContextFormatter.format("Sounds good. See you at five.", style: .chat) == "Sounds good. See you at five.")
    #expect(AppContextFormatter.format("Todo:\n1. First.\n2. Second.", style: .chat) == "Todo:\n1. First.\n2. Second.")
}
