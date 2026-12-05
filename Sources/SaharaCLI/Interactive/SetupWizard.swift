import Foundation
import SaharaCore

/// Asks how warm and for how long, when `sahara` is run with no options.
struct SetupWizard {
    struct Choice: Equatable {
        let targetCelsius: Double
        let duration: Double
    }

    static let durations: [(title: String, seconds: Double)] = [
        ("15 min", 15 * 60), ("30 min", 30 * 60), ("1 hour", 60 * 60), ("2 hours", 2 * 60 * 60),
    ]

    let terminal: Terminal

    /// Returns the user's choice, or `nil` if they cancelled.
    /// - Parameter currentCelsius: Current CPU temperature, shown for context.
    func run(currentCelsius: Double?) -> Choice? {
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
        var intro = terminal.paint("Sahara", 1) + "  let's warm things up."
        if let currentCelsius {
            intro += " Your CPU is at \(Format.celsius(currentCelsius)) right now."
        }
        terminal.line(intro)
        terminal.line("")

        var options = Preset.allCases.map {
            Menu.Option(title: $0.rawValue, detail: "CPU target \(Format.celsius($0.targetCelsius))")
        }
        options.append(Menu.Option(title: "custom", detail: "choose your own target"))
        guard let warmth = menu.choose("How warm?", options: options) else { return nil }

        let target: Double
        if warmth < Preset.allCases.count {
            target = Preset.allCases[warmth].targetCelsius
        } else {
            let suggestion = max(Preset.cozy.targetCelsius, (currentCelsius ?? 0).rounded() + 5)
            guard
                let custom = menu.number(
                    "Target",
                    initial: min(suggestion, SafetyLimits.targetCeiling),
                    range: SafetyLimits.targetFloor...SafetyLimits.targetCeiling,
                    format: Format.celsius
                )
            else { return nil }
            target = custom
        }
        terminal.line("")

        let durationOptions = Self.durations.map { Menu.Option(title: $0.title, detail: "") }
        guard let length = menu.choose("For how long?", options: durationOptions, initial: 1) else { return nil }
        terminal.line("")

        return Choice(targetCelsius: target, duration: Self.durations[length].seconds)
    }
}
