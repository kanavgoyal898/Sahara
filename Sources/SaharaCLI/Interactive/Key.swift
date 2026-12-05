/// A key press decoded from raw terminal input.
enum Key: Equatable {
    case up, down, left, right
    case enter, escape, backspace
    /// Ctrl-C, delivered as a byte when terminal signals are disabled.
    case interrupt
    case character(Character)

    /// Decodes bytes read from a terminal in non-canonical mode.
    ///
    /// - Escape sequences (`ESC [ ...` and `ESC O ...`) are consumed whole,
    ///   including parameter bytes, so keys like Delete (`ESC [ 3 ~`) or
    ///   Shift+Up (`ESC [ 1 ; 2 A`) never leak digits. Arrows are decoded,
    ///   with or without modifiers; every other sequence is ignored.
    /// - `ESC` followed by a printable byte (Option/Alt+key) is ignored.
    /// - A lone `ESC` is `.escape`. Callers should make sure a split sequence
    ///   has fully arrived first (see `RawTerminal.readKeys`).
    /// - Non-ASCII input is ignored.
    static func parse(_ bytes: [UInt8]) -> [Key] {
        var keys: [Key] = []
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            switch byte {
            case 0x1B:
                index = parseEscape(bytes, from: index, into: &keys)
                continue
            case 0x03:
                keys.append(.interrupt)
            case 0x0A, 0x0D:
                keys.append(.enter)
            case 0x08, 0x7F:
                keys.append(.backspace)
            case 0x20...0x7E:
                keys.append(.character(Character(UnicodeScalar(byte))))
            default:
                break
            }
            index += 1
        }
        return keys
    }

    /// `true` if `bytes` ends partway through an escape sequence, meaning
    /// more bytes are probably still in flight.
    static func endsWithIncompleteEscape(_ bytes: [UInt8]) -> Bool {
        guard let escape = bytes.lastIndex(of: 0x1B) else { return false }
        let tail = bytes[(escape + 1)...]
        guard let introducer = tail.first else { return true }  // Lone trailing ESC.
        guard introducer == 0x5B || introducer == 0x4F else { return false }
        // Complete once a final byte (0x40–0x7E) follows the introducer.
        return !tail.dropFirst().contains { (0x40...0x7E).contains($0) }
    }

    /// Parses an escape sequence starting at `start` (which holds ESC) and
    /// returns the index just past it.
    private static func parseEscape(_ bytes: [UInt8], from start: Int, into keys: inout [Key]) -> Int {
        let next = start + 1
        guard next < bytes.count else {
            keys.append(.escape)
            return next
        }

        switch bytes[next] {
        case 0x5B, 0x4F:  // CSI "[" or SS3 "O"
            var index = next + 1
            // Parameter bytes 0x30–0x3F, then intermediate bytes 0x20–0x2F.
            while index < bytes.count, (0x20...0x3F).contains(bytes[index]) {
                index += 1
            }
            guard index < bytes.count, (0x40...0x7E).contains(bytes[index]) else {
                return index  // Truncated sequence: drop it.
            }
            // Modified arrows (e.g. Shift+Up, `ESC [ 1 ; 2 A`) still count as arrows.
            switch bytes[index] {
            case 0x41: keys.append(.up)
            case 0x42: keys.append(.down)
            case 0x43: keys.append(.right)
            case 0x44: keys.append(.left)
            default: break
            }
            return index + 1
        case 0x1B:
            // ESC ESC: the first is a lone Escape; re-parse the second.
            keys.append(.escape)
            return next
        case 0x20...0x7E:
            return next + 1  // Option/Alt + key: ignore.
        default:
            keys.append(.escape)
            return next
        }
    }
}
