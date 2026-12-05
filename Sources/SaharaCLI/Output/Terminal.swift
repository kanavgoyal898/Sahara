import Foundation

/// Minimal terminal output helpers; colour and in-place redraw only on a TTY.
struct Terminal {
    let isInteractive: Bool

    init(isInteractive: Bool = isatty(STDOUT_FILENO) != 0) {
        self.isInteractive = isInteractive
    }

    func line(_ text: String) {
        print(text)
        fflush(stdout)
    }

    func warn(_ text: String) {
        FileHandle.standardError.write(Data("warning: \(text)\n".utf8))
    }

    func error(_ text: String) {
        FileHandle.standardError.write(Data("error: \(text)\n".utf8))
    }

    func paint(_ text: String, _ code: Int) -> String {
        isInteractive ? "\u{1B}[\(code)m\(text)\u{1B}[0m" : text
    }
}
