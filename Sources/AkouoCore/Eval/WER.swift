import Foundation

public enum WER {
    public static func rate(reference: String, hypothesis: String) -> Double {
        let r = words(reference), h = words(hypothesis)
        if r.isEmpty { return h.isEmpty ? 0 : 1 }
        var prev = Array(0...h.count)
        for i in 1...r.count {
            var cur = [i] + [Int](repeating: 0, count: h.count)
            for j in stride(from: 1, through: h.count, by: 1) {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (r[i - 1] == h[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return Double(prev[h.count]) / Double(r.count)
    }

    private static func words(_ s: String) -> [String] {
        s.lowercased().unicodeScalars
            .map { CharacterSet.alphanumerics.contains($0) || $0 == "'" || $0.properties.isWhitespace ? Character($0) : " " }
            .split(whereSeparator: { $0.isWhitespace }).map { String($0) }
    }
}
