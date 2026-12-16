import Foundation
import os

/// Switches the terminal into non-canonical, no-echo mode for key-by-key
/// input, and restores the original settings afterwards.
///
/// Restoring is idempotent and safe to call from any thread, so every exit
/// path (normal, error, forced) can call it without coordination.
enum RawTerminal {
    private static let saved = OSAllocatedUnfairLock<termios?>(initialState: nil)

    /// `_POSIX_VDISABLE`, which Swift doesn't import: turns a control key off.
    private static let disabledKey: UInt8 = 0xFF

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
            // No Ctrl-Z or Ctrl-Y: suspending would leave the shell on the
            // dashboard's screen with echo off.
            cc[Int(VSUSP)] = disabledKey
            cc[Int(VDSUSP)] = disabledKey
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

    /// How long to wait for the rest of a split escape sequence.
    static let escapeTimeoutMilliseconds: Int32 = 50

    /// Blocks until input arrives and returns the keys it contains.
    ///
    /// Returns `nil` at end of input or on a read error. An empty array means
    /// bytes arrived but none were recognised; callers should keep reading.
    /// If the input ends partway through an escape sequence (for example an
    /// arrow key split across packets over SSH), waits briefly for the rest so
    /// it isn't mistaken for a lone Escape.
    static func readKeys() -> [Key]? {
        guard var bytes = readChunk() else { return nil }
        while Key.endsWithIncompleteEscape(bytes), waitForInput(milliseconds: escapeTimeoutMilliseconds) {
            guard let more = readChunk() else { break }
            bytes += more
        }
        return Key.parse(bytes)
    }

    private static func readChunk() -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: 64)
        while true {
            let count = read(STDIN_FILENO, &buffer, buffer.count)
            if count > 0 { return Array(buffer[0..<count]) }
            if count < 0 && errno == EINTR { continue }
            return nil
        }
    }

    private static func waitForInput(milliseconds: Int32) -> Bool {
        var descriptor = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        return poll(&descriptor, 1, milliseconds) > 0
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
