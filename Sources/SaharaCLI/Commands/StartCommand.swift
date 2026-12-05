import ArgumentParser
import Foundation
import SaharaCore

struct StartCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "start",
        abstract: "Start warming.",
        discussion: """
            In a terminal, running with no options opens a short setup menu, and the
            session shows a live dashboard you can control with the keyboard:
              up/down   nudge the target by 1 °C
              1 2 3     switch to cozy, warm or toasty
              p         pause or resume
              q         stop (Ctrl-C works too)

            Presets target these CPU die temperatures:
              cozy    \(Int(Preset.cozy.targetCelsius)) °C
              warm    \(Int(Preset.warm.targetCelsius)) °C
              toasty  \(Int(Preset.toasty.targetCelsius)) °C

            Exit codes: 0 finished or stopped by you, 2 refused to start, 3 stopped for safety.
            """
    )

    static let defaultPreset = Preset.cozy
    static let defaultDuration = "30m"

    @Option(name: .shortAndLong, help: "Warmth level: \(Preset.allCases.map(\.rawValue).joined(separator: ", ")).")
    var preset: Preset?

    @Option(
        name: .shortAndLong,
        help:
            "Custom CPU target in °C (\(Int(SafetyLimits.targetFloor))–\(Int(SafetyLimits.targetCeiling))). Overrides --preset."
    )
    var target: Double?

    @Option(name: .shortAndLong, help: "How long to run, e.g. 45s, 20m, 1h30m (max 2h). Default: 30m.")
    var duration: String?

    @Option(name: .shortAndLong, help: "Worker threads (default: all cores but two).")
    var cores: Int?

    @Flag(help: "Allow running on battery power (still stops below 30%).")
    var allowBattery = false

    @Flag(help: "Allow running while Low Power Mode is on.")
    var allowLowPower = false

    @Flag(help: "Skip the setup menu and live dashboard; print plain progress lines.")
    var noInteractive = false

    func validate() throws {
        if let duration {
            do {
                _ = try SessionDuration.parse(duration)
            } catch {
                throw ValidationError(error.description)
            }
        }
        if let cores {
            let available = ProcessInfo.processInfo.activeProcessorCount
            guard (1...available).contains(cores) else {
                throw ValidationError("--cores must be between 1 and \(available).")
            }
        }
        if let target, !target.isFinite {
            throw ValidationError("--target must be a number.")
        }
    }

    func run() throws {
        let terminal = Terminal()
        let interactive = !noInteractive && RawTerminal.isAvailable
        let limits = SafetyLimits(allowBattery: allowBattery, allowLowPowerMode: allowLowPower)
        let workers = cores ?? LoadGenerator.defaultWorkerCount

        // Refuse before asking any questions if it can't run anyway.
        let probe = makeSession(target: Self.defaultPreset.targetCelsius, duration: 60, limits: limits, workers: 1)
        let initial = probe.sample()
        if case .abort(let reason) = SafetyPolicy(limits: limits).evaluate(initial) {
            terminal.error("Not starting: \(reason)")
            throw ExitCode(2)
        }

        var targetCelsius = (preset ?? Self.defaultPreset).targetCelsius
        var seconds = try SessionDuration.parse(duration ?? Self.defaultDuration)
        if let target {
            let (clamped, wasClamped) = SafetyLimits.clampTarget(target)
            if wasClamped {
                terminal.warn(
                    "Target \(Format.celsius(target)) is outside the safe range; using \(Format.celsius(clamped)).")
            }
            targetCelsius = clamped
        }

        let usesWizard = interactive && preset == nil && target == nil && duration == nil
        if usesWizard {
            guard let choice = SetupWizard(terminal: terminal).run(currentCelsius: initial.cpuCelsius) else {
                terminal.line("Cancelled.")
                return
            }
            targetCelsius = choice.targetCelsius
            seconds = choice.duration
        }

        let session = makeSession(target: targetCelsius, duration: seconds, limits: limits, workers: workers)
        // Check again right before generating load: conditions may have changed
        // while the setup menu was open.
        if case .abort(let reason) = session.preflight() {
            terminal.error("Not starting: \(reason)")
            throw ExitCode(2)
        }

        let label = target != nil ? "custom" : Dashboard.label(forTarget: targetCelsius)
        let control = SessionControl(targetCelsius: targetCelsius)
        let summary =
            interactive
            ? runWithDashboard(session, control: control, workers: workers, terminal: terminal)
            : runWithLog(
                session, control: control, label: label, seconds: seconds, workers: workers, terminal: terminal)

        terminal.line(Format.summary(summary))
        if case .aborted = summary.outcome {
            throw ExitCode(3)
        }
    }

    private func makeSession(target: Double, duration: Double, limits: SafetyLimits, workers: Int) -> HeatSession {
        HeatSession(
            config: SessionConfig(targetCelsius: target, duration: duration, limits: limits),
            temperatures: HIDTemperatureSource(),
            system: ProcessInfoSystemState(),
            power: IOKitPowerProvider(),
            load: LoadGenerator(workerCount: workers)
        )
    }

    private func runWithDashboard(
        _ session: HeatSession, control: SessionControl, workers: Int, terminal: Terminal
    ) -> SessionSummary {
        let dashboard = Dashboard(terminal: terminal, control: control, workers: workers)
        let cleanUp: @Sendable () -> Void = {
            dashboard.close()  // No late redraws onto the normal screen.
            Screen.write(Screen.leaveAlternate)
            RawTerminal.restore()
        }

        RawTerminal.enable(keepSignals: true)
        Screen.write(Screen.enterAlternate)
        defer { cleanUp() }

        let interrupt = InterruptMonitor(
            onInterrupt: {
                control.requestStop()
                dashboard.flash("Stopping...")
            },
            beforeForceExit: cleanUp
        )
        let keys = KeyReader { key in
            guard let command = KeyCommand(key) else { return }
            dashboard.flash(command.apply(to: control))
        }
        defer {
            keys.stop()
            withExtendedLifetime(interrupt) {}
        }

        dashboard.flash("Warming up...")
        return session.run(control: control, onTick: dashboard.update)
    }

    private func runWithLog(
        _ session: HeatSession, control: SessionControl, label: String, seconds: Double, workers: Int,
        terminal: Terminal
    ) -> SessionSummary {
        terminal.line(
            "Sahara \(label) → \(Format.celsius(control.targetCelsius)) for \(Format.clock(seconds)) on \(Format.cores(workers)). Ctrl-C to stop."
        )
        let interrupt = InterruptMonitor(onInterrupt: { control.requestStop() })
        let view = LiveView(terminal: terminal, label: label)
        defer { withExtendedLifetime(interrupt) {} }
        let summary = session.run(control: control, onTick: view.render)
        view.finish()
        return summary
    }
}
