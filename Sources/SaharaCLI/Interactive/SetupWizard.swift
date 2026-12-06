import Foundation
import SaharaCore

/// Asks what to warm, how warm and for how long, when `sahara` is run with no options.
struct SetupWizard {
    struct Choice: Equatable {
        let mode: HeatMode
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
    ///   - currentCPU: Current CPU temperature, shown for context.
    ///   - currentChassis: Current battery (chassis) temperature, or `nil` if there's no sensor.
    func run(currentCPU: Double?, currentChassis: Double?) -> Choice? {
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
        terminal.line(terminal.paint("Sahara", 1) + "  let's warm things up." + Self.now(currentCPU, currentChassis))
        terminal.line("")

        // 1. What to warm. Chassis mode needs a battery sensor.
        let mode: HeatMode
        if currentChassis == nil {
            mode = .cpu
        } else {
            let modes = [
                Menu.Option(title: "chassis", detail: "whole case, gently (recommended)"),
                Menu.Option(title: "cpu", detail: "faster, mostly near the hinge"),
            ]
            guard let index = menu.choose("What should get warm?", options: modes) else { return nil }
            mode = index == 0 ? .chassis : .cpu
            terminal.line("")
        }

        // 2. How warm.
        let what = mode == .chassis ? "chassis" : "CPU"
        var options = Preset.allCases.map {
            Menu.Option(title: $0.rawValue, detail: "\(what) target \(Format.celsius($0.target(for: mode)))")
        }
        options.append(Menu.Option(title: "custom", detail: "choose your own target"))
        guard let warmth = menu.choose("How warm?", options: options) else { return nil }

        let target: Double
        if warmth < Preset.allCases.count {
            target = Preset.allCases[warmth].target(for: mode)
        } else {
            let current = mode == .chassis ? currentChassis : currentCPU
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

        // 3. How long. Default to the mode's recommended length.
        let durationOptions = Self.durations.map { Menu.Option(title: $0.title, detail: "") }
        let initial = Self.durations.firstIndex { $0.seconds == mode.defaultDuration } ?? 1
        guard let length = menu.choose("For how long?", options: durationOptions, initial: initial) else {
            return nil
        }
        terminal.line("")

        return Choice(mode: mode, targetCelsius: target, duration: Self.durations[length].seconds)
    }

    private static func now(_ cpu: Double?, _ chassis: Double?) -> String {
        switch (cpu, chassis) {
        case (let cpu?, let chassis?):
            " Right now: chassis \(Format.celsius(chassis)), CPU \(Format.celsius(cpu))."
        case (let cpu?, nil):
            " Your CPU is at \(Format.celsius(cpu)) right now."
        case (nil, let chassis?):
            " Your chassis is at \(Format.celsius(chassis)) right now."
        case (nil, nil):
            ""
        }
    }
}
