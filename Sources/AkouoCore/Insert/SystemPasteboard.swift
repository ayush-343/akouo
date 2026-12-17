import AppKit

public final class SystemPasteboard: Pasteboarding, @unchecked Sendable {
    private let pb = NSPasteboard.general
    public init() {}

    public var changeCount: Int { pb.changeCount }

    public func snapshot() -> PasteboardSnapshot {
        PasteboardSnapshot(items: (pb.pasteboardItems ?? []).map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in
                item.data(forType: type).map { (type.rawValue, $0) }
            })
        })
    }

    public func restore(_ snapshot: PasteboardSnapshot) {
        pb.clearContents()
        let items = snapshot.items.map { entry -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in entry { item.setData(data, forType: NSPasteboard.PasteboardType(type)) }
            return item
        }
        pb.writeObjects(items)
    }

    public func setString(_ string: String) {
        pb.clearContents()
        pb.setString(string, forType: .string)
    }

    public func readString() -> String? {
        pb.string(forType: .string)
    }
}
