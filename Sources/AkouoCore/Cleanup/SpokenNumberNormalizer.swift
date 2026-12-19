import Foundation

/// Fast, deterministic Inverse Text Normalization (ITN) for spoken times, currencies,
/// percentages, and month-day dates. Preserves ordinary prose like "one place" untouched.
public enum SpokenNumberNormalizer {
    private static let units: [String: Int] = [
        "zero": 0, "oh": 0,
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
        "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14,
        "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19,
    ]

    private static let tens: [String: Int] = [
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
        "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90,
    ]

    private static let hourWords: [String: Int] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
    ]

    private static let ordinals: [String: Int] = [
        "first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5,
        "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10,
        "eleventh": 11, "twelfth": 12, "thirteenth": 13, "fourteenth": 14,
        "fifteenth": 15, "sixteenth": 16, "seventeenth": 17, "eighteenth": 18,
        "nineteenth": 19, "twentieth": 20, "twenty-first": 21, "twenty first": 21,
        "twenty-second": 22, "twenty second": 22, "twenty-third": 23, "twenty third": 23,
        "twenty-fourth": 24, "twenty fourth": 24, "twenty-fifth": 25, "twenty fifth": 25,
        "twenty-sixth": 26, "twenty sixth": 26, "twenty-seventh": 27, "twenty seventh": 27,
        "twenty-eighth": 28, "twenty eighth": 28, "twenty-ninth": 29, "twenty ninth": 29,
        "thirtieth": 30, "thirty-first": 31, "thirty first": 31,
    ]

    private static let months: [String] = [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December",
    ]

    private static let hourPattern = #"(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|1[0-2]|[1-9])"#
    private static let minutePattern = #"(?:oh[\s-]+(?:one|two|three|four|five|six|seven|eight|nine)|(?:twenty|thirty|forty|fifty)(?:[\s-]+(?:one|two|three|four|five|six|seven|eight|nine))?|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen)"#
    private static let meridiemPattern = #"(?:a\.?\s*m\.?|p\.?\s*m\.?)"#
    private static let numberPhrasePattern = #"(?:(?:(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million|and)(?:[\s-]+|$))+)"#

    // 1. Quarter/half past/to hour (with optional am/pm)
    private static let relativeTimeRegex = try! NSRegularExpression(
        pattern: #"\b(quarter|half)\s+(past|to)\s+(\#(hourPattern))(?:\s+(\#(meridiemPattern)))?(?![\p{L}\p{N}])"#,
        options: [.caseInsensitive]
    )

    // 2. Spoken hour + minute + am/pm (e.g. "twelve thirty pm", "nine oh five a.m.")
    private static let hourMinuteMeridiemRegex = try! NSRegularExpression(
        pattern: #"\b(\#(hourPattern))\s+(\#(minutePattern))\s+(\#(meridiemPattern))(?![\p{L}\p{N}])"#,
        options: [.caseInsensitive]
    )

    // 3. Spoken hour + o'clock (+ optional am/pm) (e.g. "seven o'clock", "seven o'clock pm")
    private static let oclockRegex = try! NSRegularExpression(
        pattern: #"\b(\#(hourPattern))\s+o['’]?clock(?:\s+(\#(meridiemPattern)))?(?![\p{L}\p{N}])"#,
        options: [.caseInsensitive]
    )

    // 4. Spoken hour + am/pm (e.g. "seven pm", "twelve p.m.")
    private static let hourMeridiemRegex = try! NSRegularExpression(
        pattern: #"\b(\#(hourPattern))\s+(\#(meridiemPattern))(?![\p{L}\p{N}])"#,
        options: [.caseInsensitive]
    )

    // 5. Contextual time without am/pm: "(at|around|by|until|from|after|before) twelve thirty"
    private static let contextualTimeRegex = try! NSRegularExpression(
        pattern: #"\b(at|around|by|until|till|from|after|before)\s+(\#(hourPattern))\s+(\#(minutePattern))\b"#,
        options: [.caseInsensitive]
    )

    // 6. Currency: "twenty five dollars and fifty cents", "fifty dollars", "ten bucks"
    private static let currencyCentsRegex = try! NSRegularExpression(
        pattern: #"\b((?:(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand)(?:[\s-]+(?:and[\s-]+)?(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand))*))\s+dollars?\s+and\s+((?:(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)(?:[\s-]+(?:one|two|three|four|five|six|seven|eight|nine))?))\s+cents?\b"#,
        options: [.caseInsensitive]
    )

    private static let currencyRegex = try! NSRegularExpression(
        pattern: #"\b((?:(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand)(?:[\s-]+(?:and[\s-]+)?(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand))*))\s+(dollars?|bucks?)\b"#,
        options: [.caseInsensitive]
    )

    // 7. Percentages: "fifty percent", "two point five percent"
    private static let decimalPercentRegex = try! NSRegularExpression(
        pattern: #"\b((?:zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)(?:[\s-]+(?:one|two|three|four|five|six|seven|eight|nine))?)\s+point\s+((?:zero|one|two|three|four|five|six|seven|eight|nine)(?:\s+(?:zero|one|two|three|four|five|six|seven|eight|nine))*)\s+per\s?cent\b"#,
        options: [.caseInsensitive]
    )

    private static let percentRegex = try! NSRegularExpression(
        pattern: #"\b((?:(?:zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred)(?:[\s-]+(?:one|two|three|four|five|six|seven|eight|nine|hundred))*))\s+per\s?cent\b"#,
        options: [.caseInsensitive]
    )

    // 8. Month + ordinal date: "March fifth", "December twenty first"
    private static let monthOrdinalRegex: NSRegularExpression = {
        let monthAlt = months.joined(separator: "|")
        let ordAlt = ordinals.keys.sorted { $0.count > $1.count }
            .map(NSRegularExpression.escapedPattern(for:))
            .joined(separator: "|")
        return try! NSRegularExpression(
            pattern: #"\b(\#(monthAlt))\s+(\#(ordAlt))\b"#,
            options: [.caseInsensitive]
        )
    }()

    public static func normalize(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var result = text
        result = replaceRelativeTimes(in: result)
        result = replaceHourMinuteMeridiem(in: result)
        result = replaceOclock(in: result)
        result = replaceHourMeridiem(in: result)
        result = replaceContextualTimes(in: result)
        result = replaceCurrency(in: result)
        result = replacePercentages(in: result)
        result = replaceMonthDates(in: result)
        return result
    }

    // MARK: - Replacement Passes

    private static func replaceRelativeTimes(in text: String) -> String {
        replaceMatches(in: text, regex: relativeTimeRegex) { match, ns in
            let frac = ns.substring(with: match.range(at: 1)).lowercased()
            let dir = ns.substring(with: match.range(at: 2)).lowercased()
            let hourStr = ns.substring(with: match.range(at: 3))
            guard var hour = parseHour(hourStr) else { return nil }
            let minute: Int
            if frac == "half" {
                guard dir == "past" else { return nil }
                minute = 30
            } else if dir == "past" {
                minute = 15
            } else {
                hour = hour == 1 ? 12 : hour - 1
                minute = 45
            }
            let mer = match.range(at: 4).location != NSNotFound
                ? " " + normalizeMeridiem(ns.substring(with: match.range(at: 4)))
                : ""
            return String(format: "%d:%02d%@", hour, minute, mer)
        }
    }

    private static func replaceHourMinuteMeridiem(in text: String) -> String {
        replaceMatches(in: text, regex: hourMinuteMeridiemRegex) { match, ns in
            guard let hour = parseHour(ns.substring(with: match.range(at: 1))),
                  let minute = parseMinute(ns.substring(with: match.range(at: 2))) else {
                return nil
            }
            let mer = normalizeMeridiem(ns.substring(with: match.range(at: 3)))
            return String(format: "%d:%02d %@", hour, minute, mer)
        }
    }

    private static func replaceOclock(in text: String) -> String {
        replaceMatches(in: text, regex: oclockRegex) { match, ns in
            guard let hour = parseHour(ns.substring(with: match.range(at: 1))) else { return nil }
            let mer = match.range(at: 2).location != NSNotFound
                ? " " + normalizeMeridiem(ns.substring(with: match.range(at: 2)))
                : ""
            return String(format: "%d:00%@", hour, mer)
        }
    }

    private static func replaceHourMeridiem(in text: String) -> String {
        replaceMatches(in: text, regex: hourMeridiemRegex) { match, ns in
            guard let hour = parseHour(ns.substring(with: match.range(at: 1))) else { return nil }
            let mer = normalizeMeridiem(ns.substring(with: match.range(at: 2)))
            return "\(hour) \(mer)"
        }
    }

    private static func replaceContextualTimes(in text: String) -> String {
        replaceMatches(in: text, regex: contextualTimeRegex) { match, ns in
            let prep = ns.substring(with: match.range(at: 1))
            guard let hour = parseHour(ns.substring(with: match.range(at: 2))),
                  let minute = parseMinute(ns.substring(with: match.range(at: 3))) else {
                return nil
            }
            return String(format: "%@ %d:%02d", prep, hour, minute)
        }
    }

    private static func replaceCurrency(in text: String) -> String {
        var result = replaceMatches(in: text, regex: currencyCentsRegex) { match, ns in
            guard let dollars = parseInteger(ns.substring(with: match.range(at: 1))),
                  let cents = parseInteger(ns.substring(with: match.range(at: 2))),
                  cents >= 0 && cents < 100 else { return nil }
            return String(format: "$%d.%02d", dollars, cents)
        }
        result = replaceMatches(in: result, regex: currencyRegex) { match, ns in
            guard let dollars = parseInteger(ns.substring(with: match.range(at: 1))) else { return nil }
            return "$\(dollars)"
        }
        return result
    }

    private static func replacePercentages(in text: String) -> String {
        var result = replaceMatches(in: text, regex: decimalPercentRegex) { match, ns in
            guard let whole = parseInteger(ns.substring(with: match.range(at: 1))) else { return nil }
            let fracTokens = ns.substring(with: match.range(at: 2))
                .lowercased()
                .split(whereSeparator: { $0.isWhitespace })
            var fracDigits = ""
            for tok in fracTokens {
                guard let d = units[String(tok)], d >= 0 && d <= 9 else { return nil }
                fracDigits.append(String(d))
            }
            guard !fracDigits.isEmpty else { return nil }
            return "\(whole).\(fracDigits)%"
        }
        result = replaceMatches(in: result, regex: percentRegex) { match, ns in
            guard let value = parseInteger(ns.substring(with: match.range(at: 1))) else { return nil }
            return "\(value)%"
        }
        return result
    }

    private static func replaceMonthDates(in text: String) -> String {
        replaceMatches(in: text, regex: monthOrdinalRegex) { match, ns in
            let monthRaw = ns.substring(with: match.range(at: 1))
            let ordRaw = ns.substring(with: match.range(at: 2)).lowercased()
            guard let day = ordinals[ordRaw] else { return nil }
            let month = months.first { $0.caseInsensitiveCompare(monthRaw) == .orderedSame } ?? monthRaw
            return "\(month) \(day)"
        }
    }

    // MARK: - Helpers

    private static func replaceMatches(
        in text: String,
        regex: NSRegularExpression,
        transform: (NSTextCheckingResult, NSString) -> String?
    ) -> String {
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }
        var out = text as NSString
        for match in matches.reversed() {
            if let replacement = transform(match, ns) {
                out = out.replacingCharacters(in: match.range, with: replacement) as NSString
            }
        }
        return out as String
    }

    private static func parseHour(_ raw: String) -> Int? {
        let lower = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if let n = Int(lower), (1...12).contains(n) { return n }
        return hourWords[lower]
    }

    private static func parseMinute(_ raw: String) -> Int? {
        let tokens = raw.lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        guard !tokens.isEmpty else { return nil }
        if tokens.count == 2 && tokens[0] == "oh", let u = units[tokens[1]], (1...9).contains(u) {
            return u
        }
        if tokens.count == 1 {
            if let u = units[tokens[0]], (10...19).contains(u) { return u }
            if let t = tens[tokens[0]], (20...50).contains(t) { return t }
            return nil
        }
        if tokens.count == 2, let t = tens[tokens[0]], (20...50).contains(t),
           let u = units[tokens[1]], (1...9).contains(u) {
            return t + u
        }
        return nil
    }

    private static func parseInteger(_ raw: String) -> Int? {
        let tokens = raw.lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { $0 != "and" }
        guard !tokens.isEmpty else { return nil }
        var total = 0
        var current = 0
        for tok in tokens {
            if let u = units[tok] {
                current += u
            } else if let t = tens[tok] {
                current += t
            } else if tok == "hundred" {
                current = (current == 0 ? 1 : current) * 100
            } else if tok == "thousand" {
                total += (current == 0 ? 1 : current) * 1000
                current = 0
            } else {
                return nil
            }
        }
        return total + current
    }

    private static func normalizeMeridiem(_ raw: String) -> String {
        raw.lowercased().contains("p") ? "PM" : "AM"
    }
}
