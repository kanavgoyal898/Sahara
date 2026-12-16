import ArgumentParser
import Foundation
import SaharaCore

struct StartCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "start",
        abstract: "Start warming.",
        discussion: """
            Sahara warms the whole case. It steers by the battery temperature, which
            sits under the palm rests, using every core and the GPU, and eases off once
            the fans speed up, so the heat stays in the case instead of leaving through
            the vents. (Macs without a battery sensor steer by the CPU.)

            Presets, as case temperature:
              cozy    \(Self.presetText(.cozy))
              warm    \(Self.presetText(.warm))
              toasty  \(Self.presetText(.toasty))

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

    static let targetNeedsBatterySensor =
        "This Mac has no battery temperature sensor, so Sahara steers by the CPU. "
        + "Use --preset instead of --target."

    private static func presetText(_ preset: Preset) -> String {
        "\(Int(preset.target(for: .chassis))) °C"
    }

    private static var caseRange: String {
        let range = HeatMode.chassis.targetRange
        return "\(Int(range.lowerBound))–\(Int(range.upperBound)) °C"
    }

    @Option(name: .shortAndLong, help: "Warmth level: \(Preset.allCases.map(\.rawValue).joined(separator: ", ")).")
    var preset: Preset?

    @Option(
        name: .shortAndLong,
        help: "Custom case temperature in °C (\(Self.caseRange)). Overrides --preset."
    )
    var target: Double?

    @Option(
        name: .shortAndLong,
        help: "How long to run, e.g. 45s, 20m, 1h30m (max 2h). Default: 45m.")
    var duration: String?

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
        if let target, !target.isFinite {
            throw ValidationError("--target must be a number.")
        }
    }

    func run() throws {
        let terminal = Terminal()
        // launchd sets XPC_SERVICE_NAME to the label of the job it's running.
        let clock = Calendar.current.dateComponents([.hour, .minute], from: Date())
        if let now = ClockTime(hour: clock.hour ?? 0, minute: clock.minute ?? 0),
            let due = WarmupSchedule.missedStart(
                label: ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"], now: now)
        {
            terminal.line("Skipped: this warm-up was due at \(due), and it's now \(now).")
            return
        }
        // Say so before asking any questions, but don't keep the lock yet: a
        // setup menu left open mustn't block a scheduled warm-up.
        _ = try acquireLock(terminal)
        let updated = ScheduleStore.standard().migrateLegacyJobs()
        if updated > 0 {
            terminal.line("Updated \(updated) scheduled warm-up\(updated == 1 ? "" : "s") for this version of Sahara.")
        }
        let interactive = !noInteractive && RawTerminal.isAvailable
        let limits = SafetyLimits(allowBattery: allowBattery, allowLowPowerMode: allowLowPower)

        // Refuse before asking any questions if it can't run anyway.
        let probe = makeSession(
            mode: .cpu, target: Self.defaultPreset.target(for: .cpu), duration: 60, limits: limits, workers: 1,
            gpu: nil)
        let initial = probe.sampleForStart()
        if case .abort(let reason) = SafetyPolicy(limits: limits).evaluate(initial) {
            terminal.error("Not starting: \(reason)")
            throw ExitCode(2)
        }

        let mode = HeatMode.suited(to: initial)
        if mode == .cpu && target != nil {
            terminal.error(Self.targetNeedsBatterySensor)
            throw ExitCode(2)
        }
        var targetCelsius = (preset ?? Self.defaultPreset).target(for: mode)
        var seconds = try duration.map { try SessionDuration.parse($0) } ?? mode.defaultDuration
        if let target {
            let (clamped, wasClamped) = SafetyLimits.clampTarget(target, for: mode)
            if wasClamped {
                terminal.warn(
                    "Target \(Format.celsius(target)) is outside the safe range (\(Self.caseRange)); "
                        + "using \(Format.celsius(clamped)).")
            }
            targetCelsius = clamped
        }

        let usesWizard = interactive && preset == nil && target == nil && duration == nil
        if usesWizard {
            let wizard = SetupWizard(terminal: terminal)
            guard let choice = wizard.run(mode: mode, current: mode.controlledCelsius(initial)) else {
                terminal.line("Cancelled.")
                return
            }
            targetCelsius = choice.targetCelsius
            seconds = choice.duration
        }

        // One session at a time: a scheduled warm-up mustn't stack on a manual one.
        let lock = try acquireLock(terminal)
        defer { withExtendedLifetime(lock) {} }

        let workers = gentle ? LoadGenerator.defaultWorkerCount : mode.defaultWorkerCount
        let gpu = gentle ? nil : GPULoadGenerator()
        if !gentle && gpu == nil {
            terminal.warn("No usable GPU found; heating with the CPU only.")
        }
        let session = makeSession(
            mode: mode, target: targetCelsius, duration: seconds, limits: limits, workers: workers, gpu: gpu,
            priority: gentle ? .utility : .userInitiated)
        let hardware: @Sendable () -> String = {
            guard let gpu else { return Format.cores(workers) }
            return Format.cores(workers) + (gpu.hasFailed ? " (GPU stopped)" : " + GPU")
        }
        // Check again right before generating load: conditions may have changed
        // while the setup menu was open.
        if case .abort(let reason) = session.preflight() {
            terminal.error("Not starting: \(reason)")
            throw ExitCode(2)
        }

        // Nobody may be at the keyboard, and an idle Mac would go back to sleep.
        let activity = ProcessInfo.processInfo.beginActivity(
            options: .idleSystemSleepDisabled, reason: "Sahara is warming this Mac")
        defer { ProcessInfo.processInfo.endActivity(activity) }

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

    private func acquireLock(_ terminal: Terminal) throws -> InstanceLock {
        guard let lock = InstanceLock.acquire() else {
            terminal.error("Not starting: another Sahara session is already running.")
            throw ExitCode(2)
        }
        return lock
    }

    private func makeSession(
        mode: HeatMode, target: Double, duration: Double, limits: SafetyLimits, workers: Int,
        gpu: GPULoadGenerator?, priority: QualityOfService = .userInitiated
    ) -> HeatSession {
        let cpu = LoadGenerator(workerCount: workers, qualityOfService: priority)
        return HeatSession(
            config: SessionConfig(mode: mode, targetCelsius: target, duration: duration, limits: limits),
            temperatures: HIDTemperatureSource(),
            system: ProcessInfoSystemState(),
            power: IOKitPowerProvider(),
            fans: SMCFanSource(),
            load: gpu.map { SplitLoad(cpu: cpu, gpu: $0) } ?? cpu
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
        let what = control.mode == .chassis ? "case" : "CPU"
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
