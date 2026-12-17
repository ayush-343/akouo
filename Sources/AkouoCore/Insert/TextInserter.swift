import Foundation
public struct PasteboardSnapshot: Equatable {
    public let items: [[String: Data]]   // per item: UTI → data
    public init(items: [[String: Data]]) { self.items = items }
}

public protocol Pasteboarding: AnyObject {
    var changeCount: Int { get }
    func snapshot() -> PasteboardSnapshot
    func restore(_ snapshot: PasteboardSnapshot)
    func setString(_ string: String)
    func readString() -> String?
}

public extension Pasteboarding {
    func readString() -> String? { nil }
}

public protocol KeyPosting: Sendable {
    func postCommandV()
    func postCommandC()
}

public extension KeyPosting {
    func postCommandC() {}
}
public protocol SecureInputChecking: Sendable { func isSecureInputEnabled() -> Bool }
public enum InsertResult: Equatable { case pasted, blockedSecureInput, empty }
public protocol TextInserting: Sendable { func insert(_ text: String) async -> InsertResult }

public final class TextInserter: TextInserting, @unchecked Sendable {
    private let pasteboard: Pasteboarding
    private let keys: KeyPosting
    private let secure: SecureInputChecking
    private let restoreDelay: Duration

    public init(pasteboard: Pasteboarding, keys: KeyPosting, secure: SecureInputChecking,
                restoreDelay: Duration = .milliseconds(500)) {
        self.pasteboard = pasteboard
        self.keys = keys
        self.secure = secure
        self.restoreDelay = restoreDelay
    }

    public func insert(_ text: String) async -> InsertResult {
        guard !text.isEmpty else { return .empty }
        let original = pasteboard.snapshot()
        pasteboard.setString(text)
        if secure.isSecureInputEnabled() { return .blockedSecureInput }
        let ourChange = pasteboard.changeCount
        keys.postCommandV()
        try? await Task.sleep(for: restoreDelay)
        if pasteboard.changeCount == ourChange { pasteboard.restore(original) }
        return .pasted
    }
}
