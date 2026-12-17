import Testing
@testable import AkouoCore

@Test func fnDoNothingIsFine() { #expect(!FnKeyUsage.needsChange(appleFnUsageType: 0)) }
@Test(arguments: [1, 2, 3]) func fnOtherUsesNeedChange(v: Int) { #expect(FnKeyUsage.needsChange(appleFnUsageType: v)) }
@Test func fnUnsetNeedsChange() { #expect(FnKeyUsage.needsChange(appleFnUsageType: nil)) }
