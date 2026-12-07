import Foundation
import SaharaCore

/// Asks how warm and for how long, when `sahara` is run with no options.
struct SetupWizard {
    struct Choice: Equatable {
        let targetCelsius: Double
        let duration: Double
    }

    static let durations: [(title: String, seconds: Double)] = [
        ("15 min", 15 * 60), ("30 min", 30 * 60), ("45 min", 45 * 60), ("1 hour", 60 * 60),
        ("2 hours", 2 * 60 * 60),
    ]

    let terminal: Terminal

    /// Returns the user's choice, or `nil` if they cancelled.
    /// - Parameters:
    ///   - mode: What Sahara steers by on this Mac, chosen from its sensors.
    ///   - current: The current temperature for `mode`, shown for context.
    func run(mode: HeatMode, current: Double?) -> Choice? {
        let restore: @Sendable () -> Void = {
            Screen.write(Screen.showCursor)
            RawTerminal.restore()
        }
        RawTerminal.enable(keepSignals: false)
        Screen.write(Screen.hideCursor)
        // Ctrl-C arrives as a key here, but SIGTERM/SIGHUP (a closed tab, `kill`)
        // must not leave the terminal without echo or a cursor.
        let interrupt = InterruptMonitor(onInterrupt: {
            restore()
            _exit(130)
        })
        defer {
            restore()
            withExtendedLifetime(interrupt) {}
        }

        let menu = Menu(terminal: terminal)
        let what = mode == .chassis ? "case" : "CPU"
        var intro = terminal.paint("Sahara", 1) + "  let's warm things up."
        if let current { intro += " Your \(what) is at \(Format.celsius(current)) right now." }
        terminal.line(intro)
        terminal.line("")

        // 1. How warm.
        var options = Preset.allCases.map {
            Menu.Option(title: $0.rawValue, detail: "\(what) to \(Format.celsius($0.target(for: mode)))")
        }
        options.append(Menu.Option(title: "custom", detail: "choose your own target"))
        guard let warmth = menu.choose("How warm?", options: options) else { return nil }

        let target: Double
        if warmth < Preset.allCases.count {
            target = Preset.allCases[warmth].target(for: mode)
        } else {
            let suggestion = max(Preset.cozy.target(for: mode), (current ?? 0).rounded() + 2)
            guard
                let custom = menu.number(
                    "Target",
                    initial: min(suggestion, mode.targetRange.upperBound),
                    range: mode.targetRange,
                    format: Format.celsius
                )
            else { return nil }
            target = custom
        }
        terminal.line("")

        // 2. How long. Default to the recommended length.
        let durationOptions = Self.durations.map { Menu.Option(title: $0.title, detail: "") }
        let initial = Self.durations.firstIndex { $0.seconds == mode.defaultDuration } ?? 1
        guard let length = menu.choose("For how long?", options: durationOptions, initial: initial) else {
            return nil
        }
        terminal.line("")

        return Choice(targetCelsius: target, duration: Self.durations[length].seconds)
    }
}
