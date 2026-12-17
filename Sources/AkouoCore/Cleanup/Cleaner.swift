public protocol Cleaner: Sendable { func clean(_ text: String) async -> String }

public struct PassthroughCleaner: Cleaner {
    public init() {}
    public func clean(_ text: String) async -> String { text }
}
