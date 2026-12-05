/// A key press decoded from raw terminal input.
enum Key: Equatable {
    case up, down, left, right
    case enter, escape, backspace
    /// Ctrl-C, delivered as a byte when terminal signals are disabled.
    case interrupt
    case character(Character)

    /// Decodes a chunk of bytes read from a terminal in non-canonical mode.
    /// Handles CSI (`ESC [ A`) and SS3 (`ESC O A`) arrow sequences; ignores
    /// anything it doesn't recognise, including non-ASCII input.
    static func parse(_ bytes: [UInt8]) -> [Key] {
        var keys: [Key] = []
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            switch byte {
            case 0x1B:
                if index + 2 < bytes.count, bytes[index + 1] == 0x5B || bytes[index + 1] == 0x4F {
                    switch bytes[index + 2] {
                    case 0x41: keys.append(.up)
                    case 0x42: keys.append(.down)
                    case 0x43: keys.append(.right)
                    case 0x44: keys.append(.left)
                    default: break
                    }
                    index += 3
                    continue
                }
                keys.append(.escape)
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
}
