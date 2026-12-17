import Foundation

public enum WAVReader {
    /// Reads 16-bit PCM mono WAV into Float samples (walks chunks to find "data").
    public static func read(_ url: URL) throws -> [Float] {
        let d = try Data(contentsOf: url)
        var p = 12
        while p + 8 <= d.count {
            let id = String(decoding: d[p..<p + 4], as: UTF8.self)
            let size = Int(d[p + 4..<p + 8].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.littleEndian)
            if id == "data" {
                let end = min(p + 8 + size, d.count)
                return stride(from: p + 8, to: end - 1, by: 2).map {
                    Float(Int16(littleEndian: d[$0..<$0 + 2].withUnsafeBytes { $0.loadUnaligned(as: Int16.self) })) / 32768
                }
            }
            p += 8 + size + (size & 1)
        }
        throw CocoaError(.fileReadCorruptFile)
    }
}
