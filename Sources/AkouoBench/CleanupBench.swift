import AkouoCore
import Foundation

struct CleanupCaseRow: Decodable {
    let input: String
    let expected: String
    let skill: String
    let noisy: Bool
    let source: String

    enum CodingKeys: String, CodingKey {
        case input, expected, output, skill, noisy, source
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        input = try c.decode(String.self, forKey: .input)
        if let exp = try c.decodeIfPresent(String.self, forKey: .expected) {
            expected = exp
        } else {
            expected = try c.decode(String.self, forKey: .output)
        }
        skill = try c.decodeIfPresent(String.self, forKey: .skill) ?? "unknown"
        noisy = try c.decodeIfPresent(Bool.self, forKey: .noisy) ?? false
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? "rule"
    }

    var groupKey: String {
        skill + (noisy ? " noisy" : "") + (source == "tts" ? " tts" : "")
    }
}

struct MetricBlock: Codable {
    let n: Int
    let exact: Double
    let baseline: Double
    let guardPass: Double
    let overEdit: Double
    let underEdit: Double
    let gateSkip: Double
    let p50Ms: Double
    let p95Ms: Double
    let p95MsLe60: Double

    enum CodingKeys: String, CodingKey {
        case n, exact, baseline
        case guardPass = "guard_pass"
        case overEdit = "over_edit"
        case underEdit = "under_edit"
        case gateSkip = "gate_skip"
        case p50Ms = "p50_ms"
        case p95Ms = "p95_ms"
        case p95MsLe60 = "p95_ms_le60"
    }
}

struct CleanupBenchReport: Codable {
    let overall: MetricBlock
    let byGroup: [String: MetricBlock]

    enum CodingKeys: String, CodingKey {
        case overall
        case byGroup = "by_group"
    }
}

enum CleanupBenchError: Error, CustomStringConvertible {
    case usage(String)
    case emptyDataset(String)

    var description: String {
        switch self {
        case .usage(let msg): return msg
        case .emptyDataset(let path): return "No rows loaded from \(path)"
        }
    }
}

private func normalize(_ s: String) -> String {
    let straight = s
        .replacingOccurrences(of: "\u{201C}", with: "\"")
        .replacingOccurrences(of: "\u{201D}", with: "\"")
        .replacingOccurrences(of: "\u{2018}", with: "'")
        .replacingOccurrences(of: "\u{2019}", with: "'")
    return straight
        .split(separator: "\n", omittingEmptySubsequences: false)
        .map { line -> String in
            var s = String(line)
            while let last = s.last, last == " " || last == "\t" || last == "\r" {
                s.removeLast()
            }
            return s
        }
        .joined(separator: "\n")
}

private func percentile(_ xs: [Double], q: Double) -> Double {
    guard !xs.isEmpty else { return 0 }
    let s = xs.sorted()
    return s[min(s.count - 1, Int(q * Double(s.count)))]
}

private func loadCases(from path: String) throws -> [CleanupCaseRow] {
    let url = URL(fileURLWithPath: path)
    let data = try Data(contentsOf: url)
    let decoder = JSONDecoder()
    if url.pathExtension.lowercased() == "json" {
        return try decoder.decode([CleanupCaseRow].self, from: data)
    }
    let text = String(decoding: data, as: UTF8.self)
    var rows: [CleanupCaseRow] = []
    for line in text.components(separatedBy: .newlines) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { continue }
        rows.append(try decoder.decode(CleanupCaseRow.self, from: Data(trimmed.utf8)))
    }
    return rows
}

private struct ScoredRow {
    let row: CleanupCaseRow
    let rawOut: String?
    let pasted: String
    let gateSkipped: Bool
    let ms: Double
    let wordCount: Int
}

private func makeBlock(_ rows: [ScoredRow]) -> MetricBlock {
    let n = rows.count
    guard n > 0 else {
        return MetricBlock(n: 0, exact: 0, baseline: 0, guardPass: 0, overEdit: 0, underEdit: 0, gateSkip: 0, p50Ms: 0, p95Ms: 0, p95MsLe60: 0)
    }
    let same = rows.filter { $0.row.skill == "same" }
    let edits = rows.filter { $0.row.skill != "same" }
    let ms = rows.map(\.ms)
    let msLe60 = rows.filter { $0.wordCount <= 60 }.map(\.ms)

    let exact = Double(rows.filter { normalize($0.pasted) == normalize($0.row.expected) }.count) / Double(n)
    let baseline = Double(rows.filter { normalize($0.row.input) == normalize($0.row.expected) }.count) / Double(n)
    let guardPass = Double(rows.filter {
        guard let raw = $0.rawOut else { return false }
        return Guard.check(input: $0.row.input, output: raw)
    }.count) / Double(n)
    let overEdit = same.isEmpty ? 0.0 : Double(same.filter { $0.pasted != $0.row.input }.count) / Double(same.count)
    let underEdit = edits.isEmpty ? 0.0 : Double(edits.filter { $0.pasted == $0.row.input }.count) / Double(edits.count)
    let gateSkip = Double(rows.filter(\.gateSkipped).count) / Double(n)

    func round4(_ v: Double) -> Double { (v * 10000).rounded() / 10000 }
    func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    return MetricBlock(
        n: n,
        exact: round4(exact),
        baseline: round4(baseline),
        guardPass: round4(guardPass),
        overEdit: round4(overEdit),
        underEdit: round4(underEdit),
        gateSkip: round4(gateSkip),
        p50Ms: round2(percentile(ms, q: 0.5)),
        p95Ms: round2(percentile(ms, q: 0.95)),
        p95MsLe60: round2(percentile(msLe60.isEmpty ? ms : msLe60, q: 0.95))
    )
}

func runCleanupBench(args: [String]) async throws {
    if args.count == 3, args[0] == "--compare" {
        try runCompare(pathA: args[1], pathB: args[2])
        return
    }

    guard let datasetPath = args.first, !datasetPath.hasPrefix("--") else {
        throw CleanupBenchError.usage("usage: akouo-bench cleanup <dataset.jsonl|json> [--model <gguf>] | --compare <a.json> <b.json>")
    }

    var modelPath: String? = nil
    var idx = 1
    while idx < args.count {
        if args[idx] == "--model", idx + 1 < args.count {
            modelPath = args[idx + 1]
            idx += 2
        } else {
            throw CleanupBenchError.usage("unknown option: \(args[idx])")
        }
    }

    let modelURL: URL
    let manifest: ModelManifest
    if let modelPath {
        modelURL = URL(fileURLWithPath: modelPath)
        let manifestURL = modelURL.deletingLastPathComponent().appendingPathComponent("manifest.json")
        manifest = try ModelManifest.load(from: manifestURL)
    } else if let installed = CleanupModelStore().installed() {
        (modelURL, manifest) = installed
    } else {
        throw CleanupBenchError.usage("No --model given and no cleanup model installed in \(CleanupModelStore.defaultDirectory.path)")
    }

    let cases = try loadCases(from: datasetPath)
    guard !cases.isEmpty else { throw CleanupBenchError.emptyDataset(datasetPath) }

    let cleaner = try QwenCleaner(modelURL: modelURL, manifest: manifest)
    await cleaner.warmUp()

    var scored: [ScoredRow] = []
    scored.reserveCapacity(cases.count)

    for c in cases {
        let skipped = !CleanupGate.needsModel(c.input)
        let t0 = ContinuousClock.now
        let rawOut = await cleaner.format(c.input)
        let dt = t0.duration(to: .now)
        let ms = Double(dt.components.seconds) * 1000.0 + Double(dt.components.attoseconds) / 1e15
        let pasted: String
        if let rawOut, Guard.check(input: c.input, output: rawOut) {
            pasted = rawOut
        } else {
            pasted = c.input
        }
        let wc = c.input.split(whereSeparator: \.isWhitespace).count
        scored.append(ScoredRow(row: c, rawOut: rawOut, pasted: pasted, gateSkipped: skipped, ms: ms, wordCount: wc))
    }

    var grouped: [String: [ScoredRow]] = [:]
    for s in scored {
        grouped[s.row.groupKey, default: []].append(s)
    }

    let report = CleanupBenchReport(
        overall: makeBlock(scored),
        byGroup: grouped.mapValues(makeBlock)
    )
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let outData = try encoder.encode(report)
    print(String(decoding: outData, as: UTF8.self))
}

private func runCompare(pathA: String, pathB: String) throws {
    let decoder = JSONDecoder()
    let a = try decoder.decode(CleanupBenchReport.self, from: Data(contentsOf: URL(fileURLWithPath: pathA)))
    let b = try decoder.decode(CleanupBenchReport.self, from: Data(contentsOf: URL(fileURLWithPath: pathB)))

    func diff(_ x: MetricBlock, _ y: MetricBlock) -> [String: Double] {
        func r4(_ v: Double) -> Double { (v * 10000).rounded() / 10000 }
        func r2(_ v: Double) -> Double { (v * 100).rounded() / 100 }
        return [
            "exact": r4(y.exact - x.exact),
            "guard_pass": r4(y.guardPass - x.guardPass),
            "over_edit": r4(y.overEdit - x.overEdit),
            "under_edit": r4(y.underEdit - x.underEdit),
            "gate_skip": r4(y.gateSkip - x.gateSkip),
            "p50_ms": r2(y.p50Ms - x.p50Ms),
            "p95_ms": r2(y.p95Ms - x.p95Ms),
            "p95_ms_le60": r2(y.p95MsLe60 - x.p95MsLe60),
        ]
    }

    var byGroup: [String: [String: Double]] = [:]
    for key in Set(a.byGroup.keys).intersection(b.byGroup.keys).sorted() {
        byGroup[key] = diff(a.byGroup[key]!, b.byGroup[key]!)
    }

    let payload: [String: Any] = [
        "overall": diff(a.overall, b.overall),
        "by_group": byGroup,
    ]
    let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    print(String(decoding: data, as: UTF8.self))
}
