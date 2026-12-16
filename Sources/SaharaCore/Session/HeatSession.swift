/// Runs the sample → safety → control → load loop until the time is up,
/// the user stops it, or a safety rule trips. Load is always stopped on exit.
///
/// A `SessionControl` lets another thread change the target, pause, or stop
/// while the session runs. Safety rules are evaluated on every tick, paused or not.
/// The session timer keeps running while paused, so a session never lasts longer
/// than its configured duration; paused time doesn't count toward average effort.
///
/// In chassis mode a slow `ChassisController` sets the CPU aim from battery
/// temperature, and a `FanGovernor` caps effort to hold the fans near 45% of
/// their range; in cpu mode the aim is the target itself. Either
/// way, `HeatController` turns the aim into load and the safety policy has the
/// final say on every tick.
public final class HeatSession {
    /// Longest step the controllers see, in ticks. After a long gap (the Mac
    /// slept, or the process was suspended) this keeps the ramp limit meaningful.
    static let maximumTicksPerStep = 5.0

    /// Seconds between tries when a sensor read fails before starting.
    static let startRetryInterval = 0.2

    private let config: SessionConfig
    private let temperatures: any TemperatureSource
    private let system: any SystemStateProvider
    private let power: any PowerProvider
    private let fans: any FanSource
    private let load: any LoadSink
    private let clock: any SessionClock
    private let policy: SafetyPolicy

    private var sensorFailures = 0

    public init(
        config: SessionConfig,
        temperatures: any TemperatureSource,
        system: any SystemStateProvider,
        power: any PowerProvider,
        fans: any FanSource = NoFanSource(),
        load: any LoadSink,
        clock: any SessionClock = SystemClock()
    ) {
        self.config = config
        self.temperatures = temperatures
        self.system = system
        self.power = power
        self.fans = fans
        self.load = load
        self.clock = clock
        self.policy = SafetyPolicy(limits: config.limits)
    }

    /// Samples everything the safety policy needs.
    public func sample() -> Readings {
        var cpu: Double?
        var battery: Double?
        do {
            let snapshot = try temperatures.read()
            cpu = snapshot.cpuMax  // Hottest die: the conservative choice.
            battery = snapshot.battery
            // Chassis mode steers by the battery and relies on its emergency
            // stop, so a read without it is as blind as a failed one.
            let isBlind = config.mode == .chassis && battery == nil
            sensorFailures = isBlind ? sensorFailures + 1 : 0
        } catch {
            sensorFailures += 1
        }
        return Readings(
            cpuCelsius: cpu,
            batteryCelsius: battery,
            thermalLevel: system.thermalLevel,
            isLowPowerModeEnabled: system.isLowPowerModeEnabled,
            power: power.status(),
            consecutiveSensorFailures: sensorFailures,
            fans: fans.read()
        )
    }

    /// Samples before a session starts, trying again if a read fails or has no
    /// battery temperature. A single glitch mustn't look like a Mac without a
    /// battery sensor. If every read fails, the safety policy refuses to start.
    public func sampleForStart() -> Readings {
        var readings = sample()
        var attempts = 1
        while readings.consecutiveSensorFailures > 0 || readings.batteryCelsius == nil,
            attempts < config.limits.maxConsecutiveSensorFailures
        {
            clock.sleep(Self.startRetryInterval)
            readings = sample()
            attempts += 1
        }
        return readings
    }

    /// Checks whether a session may start, without generating any load.
    public func preflight() -> SafetyDecision {
        let readings = sampleForStart()
        if config.mode == .chassis && readings.batteryCelsius == nil {
            return .abort(.chassisSensorUnavailable)
        }
        return policy.evaluate(readings)
    }

    /// Runs the session to completion.
    /// - Parameters:
    ///   - control: Live controls. Defaults to one at the configured target.
    ///   - onTick: Called after each control update, on the calling thread.
    public func run(
        control: SessionControl? = nil,
        onTick: (TickReport) -> Void = { _ in }
    ) -> SessionSummary {
        let control = control ?? SessionControl(targetCelsius: config.targetCelsius, mode: config.mode)
        precondition(control.mode == config.mode, "SessionControl mode must match the session's mode")
        let start = clock.now()
        var controller = HeatController()
        var chassisController = ChassisController()
        var fanGovernor = FanGovernor()
        var startChassis: Double?
        var lastChassis: Double?
        var startCelsius: Double?
        var peak: Double?
        var last: Double?
        var dutyTotal = 0.0
        var ticks = 0
        var heatingTicks = 0
        var lastTick = start
        var outcome = SessionOutcome.completed

        load.start()
        defer {
            load.setDuty(0)
            load.stop()
        }

        loop: while true {
            if control.isStopRequested {
                outcome = .interrupted
                break
            }
            let now = clock.now()
            let elapsed = now - start
            if elapsed >= config.duration {
                outcome = .completed
                break
            }

            let readings = sample()
            if let cpu = readings.cpuCelsius {
                if startCelsius == nil { startCelsius = cpu }
                peak = max(peak ?? cpu, cpu)
                last = cpu
            }
            if let chassis = readings.batteryCelsius {
                if startChassis == nil { startChassis = chassis }
                lastChassis = chassis
            }

            switch policy.evaluate(readings) {
            case .abort(let reason):
                load.setDuty(0)
                outcome = .aborted(reason)
                break loop

            case .proceed(let maxDuty, let warning):
                let dt =
                    ticks == 0
                    ? config.tickInterval : min(now - lastTick, config.tickInterval * Self.maximumTicksPerStep)
                if !load.isRunning && !load.hasFailed {
                    // The watchdog ended the work while this loop was held up,
                    // for example by Ctrl-Z and `fg`. Wait for the old workers
                    // to exit, then start again and ramp up from zero.
                    load.stop()
                    load.start()
                    controller.reset()
                }
                let target = control.targetCelsius
                let isPaused = control.isPaused
                var notes = [warning].compactMap { $0 }

                let aim: Double
                var effortCap = maxDuty
                switch config.mode {
                case .cpu:
                    aim = target
                case .chassis:
                    let fanLoad = readings.fans?.load
                    if !isPaused {
                        _ = chassisController.update(
                            target: target, chassis: readings.batteryCelsius, fanLoad: fanLoad, dt: dt)
                        _ = fanGovernor.update(fanLoad: fanLoad, dt: dt)
                    }
                    aim = chassisController.aimCelsius
                    let chassisCap = ChassisController.effortCap(target: target, chassis: readings.batteryCelsius)
                    effortCap = min(maxDuty, fanGovernor.cap, chassisCap)
                    if !isPaused && fanGovernor.isLimiting {
                        notes.append("fans are up, easing off so heat stays in the case")
                    }
                }

                let duty: Double
                if isPaused {
                    // Restart from zero after a pause so the ramp-up limit applies again.
                    controller.reset()
                    duty = 0
                } else {
                    duty = controller.update(target: aim, current: readings.cpuCelsius, dt: dt, maxDuty: effortCap)
                }
                load.setDuty(duty)  // Also refreshes the load watchdog while paused.
                if !isPaused {
                    dutyTotal += duty
                    heatingTicks += 1
                }
                ticks += 1
                lastTick = now
                onTick(
                    TickReport(
                        mode: config.mode,
                        elapsed: elapsed,
                        remaining: config.duration - elapsed,
                        duration: config.duration,
                        target: target,
                        aimCelsius: aim,
                        readings: readings,
                        duty: duty,
                        maxDuty: effortCap,
                        isPaused: isPaused,
                        warning: notes.isEmpty ? nil : notes.joined(separator: "; ")
                    ))
            }

            // Sleep in short slices so stop requests are handled promptly.
            let slices = 10
            for _ in 0..<slices {
                if control.isStopRequested { break }
                clock.sleep(config.tickInterval / Double(slices))
            }
        }

        return SessionSummary(
            mode: config.mode,
            outcome: outcome,
            elapsed: clock.now() - start,
            startCelsius: startCelsius,
            peakCelsius: peak,
            endCelsius: last,
            startChassisCelsius: startChassis,
            endChassisCelsius: lastChassis,
            averageDuty: heatingTicks == 0 ? 0 : dutyTotal / Double(heatingTicks)
        )
    }
}
