import ArgumentParser
import Foundation
import SaharaCore

struct StartCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "start",
        abstract: "Start warming.",
        discussion: """
            Modes:
              chassis  Warm the whole case (default). Steers by battery temperature,
                       which sits under the palm rests, and eases off when the fans
                       speed up so the heat stays inside instead of leaving the vents.
              cpu      Steer by CPU temperature. Warms faster, but mostly near the hinge.

            Preset targets:
                      chassis   cpu
              cozy    \(Self.presetColumn(.cozy))
              warm    \(Self.presetColumn(.warm))
              toasty  \(Self.presetColumn(.toasty))

            In a terminal, running with no options opens a short setup menu, and the
            session shows a live dashboard you can control with the keyboard:
              up/down   nudge the target by 1 °C
              1 2 3     switch to cozy, warm or toasty
              p         pause or resume
              q         stop (Ctrl-C works too)

            Exit codes: 0 finished or stopped by you, 2 refused to start, 3 stopped for safety.
            """
    )

    static let defaultPreset = Preset.cozy
    static let defaultMode = HeatMode.chassis

    private static func presetColumn(_ preset: Preset) -> String {
        "\(Int(preset.target(for: .chassis))) °C     \(Int(preset.target(for: .cpu))) °C"
    }

    private static func rangeText(_ mode: HeatMode) -> String {
        "\(Int(mode.targetRange.lowerBound))–\(Int(mode.targetRange.upperBound))"
    }

    @Option(name: .shortAndLong, help: "What to steer by: chassis (default) or cpu.")
    var mode: HeatMode?

    @Option(name: .shortAndLong, help: "Warmth level: \(Preset.allCases.map(\.rawValue).joined(separator: ", ")).")
    var preset: Preset?

    @Option(
        name: .shortAndLong,
        help: ArgumentHelp(
            "Custom target in °C. Overrides --preset.",
            discussion: "chassis: \(Self.rangeText(.chassis)) °C (battery); cpu: \(Self.rangeText(.cpu)) °C."
        )
    )
    var target: Double?

    @Option(
        name: .shortAndLong,
        help: "How long to run, e.g. 45s, 20m, 1h30m (max 2h). Default: 45m for chassis, 30m for cpu.")
    var duration: String?

    @Option(
        name: .shortAndLong, help: "Worker threads (default: every core for chassis, all but two for cpu).")
    var cores: Int?

    @Flag(
        name: .customLong("no-gpu"), help: "Heat with the CPU only. The GPU adds heat but can make animations stutter.")
    var noGPU = false

    @Flag(help: "In chassis mode, ease off once the fans pass 45% of their range. Quieter, but slower.")
    var quiet = false

    @Flag(
        help: """
            Go easy on a busy Mac: low priority, two cores left free and no GPU. \
            Warms more slowly.
            """)
    var gentle = false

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
        // One session at a time: a scheduled warm-up mustn't stack on a manual one.
        guard let lock = InstanceLock.acquire() else {
            terminal.error("Not starting: another Sahara session is already running.")
            throw ExitCode(2)
        }
        defer { withExtendedLifetime(lock) {} }
        let interactive = !noInteractive && RawTerminal.isAvailable
        let limits = SafetyLimits(allowBattery: allowBattery, allowLowPowerMode: allowLowPower)

        // Refuse before asking any questions if it can't run anyway.
        let probe = makeSession(
            mode: .cpu, target: Self.defaultPreset.target(for: .cpu), duration: 60, limits: limits, workers: 1,
            gpu: nil)
        let initial = probe.sample()
        if case .abort(let reason) = SafetyPolicy(limits: limits).evaluate(initial) {
            terminal.error("Not starting: \(reason)")
            throw ExitCode(2)
        }

        var mode = self.mode ?? Self.defaultMode
        var targetCelsius = (preset ?? Self.defaultPreset).target(for: mode)
        var seconds = try duration.map { try SessionDuration.parse($0) } ?? mode.defaultDuration
        if let target {
            let (clamped, wasClamped) = SafetyLimits.clampTarget(target, for: mode)
            if wasClamped {
                terminal.warn(
                    "Target \(Format.celsius(target)) is outside the safe \(mode.rawValue) range "
                        + "(\(Self.rangeText(mode)) °C); using \(Format.celsius(clamped)).")
            }
            targetCelsius = clamped
        }

        let usesWizard = interactive && self.mode == nil && preset == nil && target == nil && duration == nil
        if usesWizard {
            let wizard = SetupWizard(terminal: terminal)
            guard let choice = wizard.run(currentCPU: initial.cpuCelsius, currentChassis: initial.batteryCelsius)
            else {
                terminal.line("Cancelled.")
                return
            }
            mode = choice.mode
            targetCelsius = choice.targetCelsius
            seconds = choice.duration
        }

        let workers = cores ?? (gentle ? LoadGenerator.defaultWorkerCount : mode.defaultWorkerCount)
        let wantsGPU = !noGPU && !gentle
        let gpu = wantsGPU ? GPULoadGenerator() : nil
        if wantsGPU && gpu == nil {
            terminal.warn("No usable GPU found; heating with the CPU only.")
        }
        let session = makeSession(
            mode: mode, target: targetCelsius, duration: seconds, limits: limits, workers: workers, gpu: gpu,
            priority: gentle ? .utility : .userInitiated,
            fanLoadThreshold: quiet
                ? ChassisController.quietFanLoadThreshold : ChassisController.defaultFanLoadThreshold)
        let hardware: @Sendable () -> String = {
            guard let gpu else { return Format.cores(workers) }
            return Format.cores(workers) + (gpu.hasFailed ? " (GPU stopped)" : " + GPU")
        }
        // Check again right before generating load: conditions may have changed
        // while the setup menu was open, and chassis mode needs a battery sensor.
        if case .abort(let reason) = session.preflight() {
            terminal.error("Not starting: \(reason)")
            throw ExitCode(2)
        }

        let label = target != nil ? "custom" : Dashboard.label(forTarget: targetCelsius, mode: mode)
        let control = SessionControl(targetCelsius: targetCelsius, mode: mode)
        let summary =
            interactive
            ? runWithDashboard(session, control: control, hardware: hardware, terminal: terminal)
            : runWithLog(
                session, control: control, label: label, seconds: seconds, hardware: hardware, terminal: terminal)

        terminal.line(Format.summary(summary))
        if gpu?.hasFailed == true {
            terminal.warn("The GPU reported an error partway through, so heating continued on the CPU only.")
        }
        if case .aborted = summary.outcome {
            throw ExitCode(3)
        }
    }

    private func makeSession(
        mode: HeatMode, target: Double, duration: Double, limits: SafetyLimits, workers: Int,
        gpu: GPULoadGenerator?, priority: QualityOfService = .userInitiated,
        fanLoadThreshold: Double = ChassisController.defaultFanLoadThreshold
    ) -> HeatSession {
        let cpu = LoadGenerator(workerCount: workers, qualityOfService: priority)
        return HeatSession(
            config: SessionConfig(
                mode: mode, targetCelsius: target, duration: duration, limits: limits,
                fanLoadThreshold: fanLoadThreshold),
            temperatures: HIDTemperatureSource(),
            system: ProcessInfoSystemState(),
            power: IOKitPowerProvider(),
            fans: SMCFanSource(),
            load: gpu.map { CompositeLoad([cpu, $0]) } ?? cpu
        )
    }

    private func runWithDashboard(
        _ session: HeatSession, control: SessionControl, hardware: @escaping @Sendable () -> String,
        terminal: Terminal
    ) -> SessionSummary {
        let dashboard = Dashboard(terminal: terminal, control: control, hardware: hardware)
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
        let resize = ResizeMonitor(onResize: dashboard.redraw)
        defer {
            keys.stop()
            withExtendedLifetime((interrupt, resize)) {}
        }

        dashboard.flash(control.mode == .chassis ? "Warming up. A cold case takes about 30 minutes." : "Warming up...")
        return session.run(control: control, onTick: dashboard.update)
    }

    private func runWithLog(
        _ session: HeatSession, control: SessionControl, label: String, seconds: Double,
        hardware: @Sendable () -> String,
        terminal: Terminal
    ) -> SessionSummary {
        let what = control.mode == .chassis ? "chassis" : "CPU"
        terminal.line(
            "Sahara \(label): \(what) → \(Format.celsius(control.targetCelsius)) for \(Format.clock(seconds)) "
                + "on \(hardware()). Ctrl-C to stop."
        )
        let interrupt = InterruptMonitor(onInterrupt: { control.requestStop() })
        let view = LiveView(terminal: terminal, label: label)
        defer { withExtendedLifetime(interrupt) {} }
        let summary = session.run(control: control, onTick: view.render)
        view.finish()
        return summary
    }
}
