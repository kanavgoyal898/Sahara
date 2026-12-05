/// Runs the sample → safety → control → load loop until the time is up,
/// the user stops it, or a safety rule trips. Load is always stopped on exit.
///
/// A `SessionControl` lets another thread change the target, pause, or stop
/// while the session runs. Safety rules are evaluated on every tick, paused or not.
/// The session timer keeps running while paused, so a session never lasts longer
/// than its configured duration; paused time doesn't count toward average effort.
public final class HeatSession {
    private let config: SessionConfig
    private let temperatures: any TemperatureSource
    private let system: any SystemStateProvider
    private let power: any PowerProvider
    private let load: any LoadSink
    private let clock: any SessionClock
    private let policy: SafetyPolicy

    private var sensorFailures = 0

    public init(
        config: SessionConfig,
        temperatures: any TemperatureSource,
        system: any SystemStateProvider,
        power: any PowerProvider,
        load: any LoadSink,
        clock: any SessionClock = SystemClock()
    ) {
        self.config = config
        self.temperatures = temperatures
        self.system = system
        self.power = power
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
            sensorFailures = 0
        } catch {
            sensorFailures += 1
        }
        return Readings(
            cpuCelsius: cpu,
            batteryCelsius: battery,
            thermalLevel: system.thermalLevel,
            isLowPowerModeEnabled: system.isLowPowerModeEnabled,
            power: power.status(),
            consecutiveSensorFailures: sensorFailures
        )
    }

    /// Checks whether a session may start, without generating any load.
    public func preflight() -> SafetyDecision {
        policy.evaluate(sample())
    }

    /// Runs the session to completion.
    /// - Parameters:
    ///   - control: Live controls. Defaults to one at the configured target.
    ///   - onTick: Called after each control update, on the calling thread.
    public func run(
        control: SessionControl? = nil,
        onTick: (TickReport) -> Void = { _ in }
    ) -> SessionSummary {
        let control = control ?? SessionControl(targetCelsius: config.targetCelsius)
        let start = clock.now()
        var controller = HeatController()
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

            switch policy.evaluate(readings) {
            case .abort(let reason):
                load.setDuty(0)
                outcome = .aborted(reason)
                break loop

            case .proceed(let maxDuty, let warning):
                let dt = ticks == 0 ? config.tickInterval : now - lastTick
                let target = control.targetCelsius
                let isPaused = control.isPaused
                let duty: Double
                if isPaused {
                    // Restart from zero after a pause so the ramp-up limit applies again.
                    controller.reset()
                    duty = 0
                } else {
                    duty = controller.update(
                        target: target, current: readings.cpuCelsius, dt: dt, maxDuty: maxDuty)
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
                        elapsed: elapsed,
                        remaining: config.duration - elapsed,
                        duration: config.duration,
                        target: target,
                        readings: readings,
                        duty: duty,
                        maxDuty: maxDuty,
                        isPaused: isPaused,
                        warning: warning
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
            outcome: outcome,
            elapsed: clock.now() - start,
            startCelsius: startCelsius,
            peakCelsius: peak,
            endCelsius: last,
            averageDuty: heatingTicks == 0 ? 0 : dutyTotal / Double(heatingTicks)
        )
    }
}
