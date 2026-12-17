import Testing
import Foundation
@testable import AkouoCore

final class FakePasteboard: Pasteboarding, @unchecked Sendable {
    var items: [[String: Data]]
    private(set) var changeCount = 0
    var stringDuringPaste: String?
    var simulateExternalCopyAfterPaste: String?
    init(items: [[String: Data]]) { self.items = items }
    var string: String? { items.first?["public.utf8-plain-text"].flatMap { String(data: $0, encoding: .utf8) } }
    func snapshot() -> PasteboardSnapshot { PasteboardSnapshot(items: items) }
    func restore(_ snapshot: PasteboardSnapshot) { items = snapshot.items; changeCount += 1 }
    func setString(_ string: String) { items = [["public.utf8-plain-text": Data(string.utf8)]]; changeCount += 1 }
    func notePaste() {
        stringDuringPaste = string
        if let s = simulateExternalCopyAfterPaste { setString(s) }
    }
}
final class FakeKeys: KeyPosting, @unchecked Sendable {
    private(set) var count = 0
    var onPost: (() -> Void)?
    func postCommandV() { count += 1; onPost?() }
}
struct FakeSecure: SecureInputChecking {
    let value: Bool
    init(_ value: Bool) { self.value = value }
    func isSecureInputEnabled() -> Bool { value }
}

private func makeInserter(_ pb: FakePasteboard, _ keys: FakeKeys, secure: Bool = false) -> TextInserter {
    keys.onPost = { pb.notePaste() }
    return TextInserter(pasteboard: pb, keys: keys, secure: FakeSecure(secure), restoreDelay: .zero)
}

@Test func pastesAndRestores() async {
    let pb = FakePasteboard(items: [["public.utf8-plain-text": Data("old".utf8)]]); let keys = FakeKeys()
    let r = await makeInserter(pb, keys).insert("Hello")
    #expect(r == .pasted); #expect(keys.count == 1); #expect(pb.stringDuringPaste == "Hello"); #expect(pb.string == "old")
}
@Test func restoresMultiTypeClipboard() async {
    let original = [["public.png": Data([1,2,3]), "public.utf8-plain-text": Data("cap".utf8)], ["public.file-url": Data("file:///a".utf8)]]
    let pb = FakePasteboard(items: original)
    _ = await makeInserter(pb, FakeKeys()).insert("x")
    #expect(pb.snapshot() == PasteboardSnapshot(items: original))
}
@Test func doesNotRestoreIfSomeoneElseCopied() async {
    let pb = FakePasteboard(items: [["public.utf8-plain-text": Data("old".utf8)]]); pb.simulateExternalCopyAfterPaste = "new"
    _ = await makeInserter(pb, FakeKeys()).insert("x")
    #expect(pb.string == "new")
}
@Test func secureInputLeavesTextOnClipboard() async {
    let pb = FakePasteboard(items: []); let keys = FakeKeys()
    #expect(await makeInserter(pb, keys, secure: true).insert("pw") == .blockedSecureInput)
    #expect(keys.count == 0); #expect(pb.string == "pw")
}
@Test func emptyTextDoesNothing() async {
    let keys = FakeKeys()
    #expect(await makeInserter(FakePasteboard(items: []), keys).insert("") == .empty); #expect(keys.count == 0)
}
