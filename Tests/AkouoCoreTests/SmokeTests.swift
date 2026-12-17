import Testing
@testable import AkouoCore

@Test func versionIsSet() { #expect(!AkouoCore.version.isEmpty) }
