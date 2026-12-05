import Foundation
import os

/// Switches the terminal into non-canonical, no-echo mode for key-by-key
/// input, and restores the original settings afterwards.
///
/// Restoring is idempotent and safe to call from any thread, so every exit
/// path (normal, error, forced) can call it without coordination.
enum RawTerminal {
    private static let saved = OSAllocatedUnfairLock<termios?>(initialState: nil)

    /// `true` when both stdin and stdout are terminals.
    static var isAvailable: Bool {
        isatty(STDIN_FILENO) != 0 && isatty(STDOUT_FILENO) != 0
    }

    /// Enables raw input.
    /// - Parameter keepSignals: When `false`, Ctrl-C arrives as `Key.interrupt`
    ///   instead of raising SIGINT.
    static func enable(keepSignals: Bool) {
        var original = termios()
        guard tcgetattr(STDIN_FILENO, &original) == 0 else { return }
        let snapshot = original
        saved.withLock { if $0 == nil { $0 = snapshot } }

        var raw = original
        raw.c_lflag &= ~tcflag_t(ICANON | ECHO)
        if !keepSignals {
            raw.c_lflag &= ~tcflag_t(ISIG)
        }
        withUnsafeMutableBytes(of: &raw.c_cc) { cc in
            cc[Int(VMIN)] = 1
            cc[Int(VTIME)] = 0
        }
        tcsetattr(STDIN_FILENO, TCSANOW, &raw)
    }

    static func restore() {
        saved.withLock { original in
            guard var settings = original else { return }
            tcsetattr(STDIN_FILENO, TCSANOW, &settings)
            original = nil
        }
    }

    /// Blocks until at least one key is pressed.
    static func readKeys() -> [Key] {
        var buffer = [UInt8](repeating: 0, count: 32)
        let count = read(STDIN_FILENO, &buffer, buffer.count)
        guard count > 0 else { return [] }
        return Key.parse(Array(buffer[0..<count]))
    }
}

/// ANSI escape sequences for full-screen drawing.
enum Screen {
    static let enterAlternate = "\u{1B}[?1049h\u{1B}[?25l\u{1B}[2J"
    static let leaveAlternate = "\u{1B}[?25h\u{1B}[?1049l"
    static let hideCursor = "\u{1B}[?25l"
    static let showCursor = "\u{1B}[?25h"
    static let home = "\u{1B}[H"
    static let clearToEndOfLine = "\u{1B}[K"
    static let clearToEndOfScreen = "\u{1B}[J"

    static func cursorUp(_ lines: Int) -> String {
        lines > 0 ? "\u{1B}[\(lines)A" : ""
    }

    /// Writes `text` to stdout in one call to avoid flicker.
    static func write(_ text: String) {
        FileHandle.standardOutput.write(Data(text.utf8))
    }
}
