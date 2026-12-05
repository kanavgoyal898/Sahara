import Foundation

public struct SessionConfig: Sendable {
    public var targetCelsius: Double
    public var duration: TimeInterval
    public var limits: SafetyLimits
    /// Seconds between control updates.
    public var tickInterval: TimeInterval

    public init(
        targetCelsius: Double,
        duration: TimeInterval = SessionDuration.default,
        limits: SafetyLimits = SafetyLimits(),
        tickInterval: TimeInterval = 1
    ) {
        self.targetCelsius = SafetyLimits.clampTarget(targetCelsius).target
        self.duration = min(max(duration, 0), SessionDuration.maximum)
        self.limits = limits
        self.tickInterval = tickInterval
    }
}

/// One control-loop iteration, for display.
public struct TickReport: Sendable {
    public let elapsed: TimeInterval
    public let remaining: TimeInterval
    public let target: Double
    public let readings: Readings
    public let duty: Double
    public let maxDuty: Double
    public let warning: String?
}

public enum SessionOutcome: Sendable, Equatable {
    case completed
    case interrupted
    case aborted(AbortReason)
}

public struct SessionSummary: Sendable {
    public let outcome: SessionOutcome
    public let elapsed: TimeInterval
    public let startCelsius: Double?
    public let peakCelsius: Double?
    public let endCelsius: Double?
    public let averageDuty: Double
}

/// Runs the sample → safety → control → load loop until the time is up,
/// the user interrupts, or a safety rule trips. Load is always stopped on exit.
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

    public func run(
        shouldStop: () -> Bool = { false },
        onTick: (TickReport) -> Void = { _ in }
    ) -> SessionSummary {
        let start = clock.now()
        var controller = HeatController()
        var startCelsius: Double?
        var peak: Double?
        var last: Double?
        var dutyTotal = 0.0
        var ticks = 0
        var lastTick = start
        var outcome = SessionOutcome.completed

        load.start()
        defer {
            load.setDuty(0)
            load.stop()
        }

        loop: while true {
            if shouldStop() {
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
                let duty = controller.update(
                    target: config.targetCelsius, current: readings.cpuCelsius, dt: dt, maxDuty: maxDuty)
                load.setDuty(duty)
                dutyTotal += duty
                ticks += 1
                lastTick = now
                onTick(TickReport(
                    elapsed: elapsed,
                    remaining: config.duration - elapsed,
                    target: config.targetCelsius,
                    readings: readings,
                    duty: duty,
                    maxDuty: maxDuty,
                    warning: warning
                ))
            }

            // Sleep in short slices so Ctrl-C is handled promptly.
            let slices = 10
            for _ in 0..<slices {
                if shouldStop() { break }
                clock.sleep(config.tickInterval / Double(slices))
            }
        }

        return SessionSummary(
            outcome: outcome,
            elapsed: clock.now() - start,
            startCelsius: startCelsius,
            peakCelsius: peak,
            endCelsius: last,
            averageDuty: ticks == 0 ? 0 : dutyTotal / Double(ticks)
        )
    }
}
