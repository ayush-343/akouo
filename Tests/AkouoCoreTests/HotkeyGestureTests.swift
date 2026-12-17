import Testing
@testable import AkouoCore

@Test func holdThenRelease() {
    var g = HotkeyGesture()
    #expect(g.handle(.down(at: 0)) == .arm)
    #expect(g.handle(.up(at: 1.0)) == .finish)
}

@Test func shortTapDiscards() {
    var g = HotkeyGesture()
    _ = g.handle(.down(at: 0))
    #expect(g.handle(.up(at: 0.1)) == .discard)
}

@Test func exactlyMinHoldFinishes() {
    var g = HotkeyGesture()
    _ = g.handle(.down(at: 0))
    #expect(g.handle(.up(at: 0.25)) == .finish)
}

@Test func doubleTapStartsHandsFreeAndTapStops() {
    var g = HotkeyGesture()
    _ = g.handle(.down(at: 0))
    _ = g.handle(.up(at: 0.1))
    #expect(g.handle(.down(at: 0.3)) == .arm)
    #expect(g.handle(.up(at: 0.35)) == .startHandsFree)
    #expect(g.handle(.down(at: 5)) == .finish)
    #expect(g.handle(.up(at: 5.1)) == nil)
}

@Test func slowSecondTapIsJustAnotherDiscard() {
    var g = HotkeyGesture()
    _ = g.handle(.down(at: 0))
    _ = g.handle(.up(at: 0.1))
    _ = g.handle(.down(at: 0.5))
    #expect(g.handle(.up(at: 0.55)) == .discard)
}

@Test func escapeCancelsWhileHeld() {
    var g = HotkeyGesture()
    _ = g.handle(.down(at: 0))
    #expect(g.handle(.escape) == .cancel)
    #expect(g.handle(.up(at: 1)) == nil)
}

@Test func escapeIgnoredWhenIdle() {
    var g = HotkeyGesture()
    #expect(g.handle(.escape) == nil)
}

@Test func resetReturnsToIdle() {
    var g = HotkeyGesture()
    #expect(g.handle(.down(at: 0)) == .arm)
    g.reset()
    #expect(g.handle(.up(at: 1)) == nil)
    #expect(g.handle(.down(at: 2)) == .arm)
}

@Test func downWhileAwaitingUpIsFreshPress() {
    var g = HotkeyGesture()
    _ = g.handle(.down(at: 0))
    _ = g.handle(.escape)
    #expect(g.handle(.down(at: 1)) == .arm)
}

@Test func chordWhileHeldCancels() {
    var g = HotkeyGesture()
    _ = g.handle(.down(at: 0))
    #expect(g.handle(.chord) == .cancel)
    #expect(g.handle(.up(at: 1)) == nil)
    #expect(g.handle(.down(at: 2)) == .arm)
}

@Test func chordWhenIdleIgnored() {
    var g = HotkeyGesture()
    #expect(g.handle(.chord) == nil)
    #expect(g.handle(.up(at: 1)) == nil)
    #expect(g.handle(.down(at: 2)) == .arm)
}
