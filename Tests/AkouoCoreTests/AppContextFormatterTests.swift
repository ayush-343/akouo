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

@Test func detectsBrowserTabCategoriesFromWindowTitle() {
    let gmail = ActiveAppContext(bundleID: "com.google.Chrome", windowTitle: "Inbox (3) - ayush@gmail.com - Gmail - Google Chrome")
    let slackWeb = ActiveAppContext(bundleID: "company.thebrowser.Browser", windowTitle: "#engineering - Slack")
    let whatsappWeb = ActiveAppContext(bundleID: "com.apple.Safari", windowTitle: "WhatsApp")
    let github = ActiveAppContext(bundleID: "com.brave.Browser", windowTitle: "Pull Request #42 · ayush-343/akouo · GitHub")
    let gdocs = ActiveAppContext(bundleID: "com.google.Chrome", windowTitle: "Roadmap - Google Docs")

    #expect(AppContextFormatter.category(for: gmail) == .email)
    #expect(AppContextFormatter.category(for: slackWeb) == .workChat)
    #expect(AppContextFormatter.category(for: whatsappWeb) == .personalChat)
    #expect(AppContextFormatter.category(for: github) == .code)
    #expect(AppContextFormatter.category(for: gdocs) == .docs)
}

@Test func resolvesDefaultAndCustomCategoryStyles() {
    let mailCtx = ActiveAppContext(bundleID: "com.apple.mail")
    let resolvedDefault = AppContextFormatter.resolve(context: mailCtx)
    #expect(resolvedDefault.category == .email)
    #expect(resolvedDefault.tone == .formal)
    #expect(resolvedDefault.badgeLabel == "Email")

    let resolvedCustom = AppContextFormatter.resolve(
        context: mailCtx,
        categoryStyles: [.email: .casual],
        categoryAIPolish: [.email: true]
    )
    #expect(resolvedCustom.tone == .casual)
    #expect(resolvedCustom.aiPolish == true)
}

@Test func respectsPerAppStyleOverrides() {
    let overrides = ["com.apple.mail": AppFormattingStyle.chat]
    #expect(AppContextFormatter.style(forBundleID: "com.apple.mail", overrides: overrides) == .chat)
}

@Test func formalEmailSplitsGreetingCleanly() {
    let out = AppContextFormatter.format("Hi Sarah, can we move the meeting to Friday?", tone: .formal)
    #expect(out == "Hi Sarah,\n\nCan we move the meeting to Friday?")
}

@Test func veryCasualLowercasesLeadingWordWhilePreservingIAndAcronyms() {
    #expect(AppContextFormatter.format("On my way.", tone: .veryCasual) == "on my way")
    #expect(AppContextFormatter.format("I'm almost there.", tone: .veryCasual) == "I'm almost there")
    #expect(AppContextFormatter.format("API is back up.", tone: .veryCasual) == "API is back up")
    #expect(AppContextFormatter.format("Akouo is ready.", tone: .veryCasual, protectedTerms: ["akouo"]) == "Akouo is ready")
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
