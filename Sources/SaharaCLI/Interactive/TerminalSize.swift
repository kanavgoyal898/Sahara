import Foundation

/// The terminal's size in character cells.
struct TerminalSize: Equatable {
    static let fallback = TerminalSize(columns: 80, rows: 24)

    let columns: Int
    let rows: Int

    /// Reads the size of the terminal attached to stdout, or `fallback`.
    static func current() -> TerminalSize {
        var size = winsize()
        guard ioctl(STDOUT_FILENO, TIOCGWINSZ, &size) == 0, size.ws_col > 0, size.ws_row > 0 else {
            return fallback
        }
        return TerminalSize(columns: Int(size.ws_col), rows: Int(size.ws_row))
    }
}
