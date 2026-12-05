/// Width-aware text helpers that ignore ANSI escape sequences, so styled text
/// can be aligned and truncated by what the user actually sees.
///
/// Assumes every visible character is one column wide, which holds for the
/// ASCII, box-drawing and block characters Sahara draws.
enum TextLayout {
    /// Number of visible columns in `text`.
    static func width(_ text: String) -> Int {
        var count = 0
        var inEscape = false
        for scalar in text.unicodeScalars {
            if inEscape {
                if (0x40...0x7E).contains(scalar.value) && scalar != "[" { inEscape = false }
            } else if scalar == "\u{1B}" {
                inEscape = true
            } else if scalar.properties.generalCategory != .nonspacingMark {
                count += 1
            }
        }
        return count
    }

    /// Pads `text` with spaces on the right to exactly `width` columns, truncating if longer.
    static func padRight(_ text: String, to width: Int) -> String {
        let current = self.width(text)
        if current > width { return truncate(text, to: width) }
        return text + String(repeating: " ", count: width - current)
    }

    /// Pads `text` with spaces on the left to exactly `width` columns, truncating if longer.
    static func padLeft(_ text: String, to width: Int) -> String {
        let current = self.width(text)
        if current > width { return truncate(text, to: width) }
        return String(repeating: " ", count: width - current) + text
    }

    /// Cuts `text` to at most `width` visible columns, keeping escape sequences
    /// intact. If anything was cut, ends with `ellipsis` (when given) and, for
    /// styled text, a style reset.
    static func truncate(_ text: String, to width: Int, ellipsis: String? = nil) -> String {
        guard self.width(text) > width else { return text }
        let marker = ellipsis.map { self.width($0) <= width ? $0 : "" } ?? ""
        let width = width - self.width(marker)
        var result = ""
        var count = 0
        var inEscape = false
        for scalar in text.unicodeScalars {
            if inEscape {
                result.unicodeScalars.append(scalar)
                if (0x40...0x7E).contains(scalar.value) && scalar != "[" { inEscape = false }
            } else if scalar == "\u{1B}" {
                inEscape = true
                result.unicodeScalars.append(scalar)
            } else {
                guard count < width else { continue }
                result.unicodeScalars.append(scalar)
                count += 1
            }
        }
        let reset = text.unicodeScalars.contains("\u{1B}") ? "\u{1B}[0m" : ""
        return result + reset + marker
    }
}
