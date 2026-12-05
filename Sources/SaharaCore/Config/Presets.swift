import Foundation

/// Named warmth levels, expressed as CPU die temperature targets.
///
/// Apple Silicon idles around 40–60 °C and is designed to run up to ~100 °C,
/// so these sit comfortably inside the normal operating envelope.
public enum Preset: String, CaseIterable, Sendable {
    case cozy, warm, toasty

    public var targetCelsius: Double {
        switch self {
        case .cozy: 65
        case .warm: 72
        case .toasty: 80
        }
    }

    public var emoji: String {
        switch self {
        case .cozy: "🧣"
        case .warm: "☕️"
        case .toasty: "🔥"
        }
    }
}

/// Session length bounds and parsing of human-friendly durations.
public enum SessionDuration {
    public static let `default`: Double = 30 * 60
    public static let minimum: Double = 10
    public static let maximum: Double = 2 * 60 * 60

    public enum ParseError: Error, Equatable, CustomStringConvertible {
        case invalid(String)
        case outOfRange(String)

        public var description: String {
            switch self {
            case .invalid(let text):
                "'\(text)' is not a duration. Try 45s, 20m, 1h or 1h30m."
            case .outOfRange(let text):
                "'\(text)' is outside the allowed range of 10s to 2h."
            }
        }
    }

    /// Parses `90s`, `20m`, `1h`, `1h30m`, or a bare number of minutes.
    public static func parse(_ text: String) throws(ParseError) -> Double {
        let trimmed = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !trimmed.isEmpty else { throw .invalid(text) }

        let seconds: Double
        if let minutes = Double(trimmed) {
            seconds = minutes * 60
        } else {
            var total = 0.0
            var number = ""
            var sawUnit = false
            for character in trimmed {
                if character.isNumber || character == "." {
                    number.append(character)
                    continue
                }
                guard let value = Double(number) else { throw .invalid(text) }
                switch character {
                case "h": total += value * 3600
                case "m": total += value * 60
                case "s": total += value
                default: throw .invalid(text)
                }
                number = ""
                sawUnit = true
            }
            guard sawUnit, number.isEmpty else { throw .invalid(text) }
            seconds = total
        }

        guard seconds.isFinite, (minimum...maximum).contains(seconds) else { throw .outOfRange(text) }
        return seconds
    }
}
