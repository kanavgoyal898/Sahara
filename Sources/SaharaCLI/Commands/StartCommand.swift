import ArgumentParser
import Foundation
import SaharaCore

struct StartCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "start",
        abstract: "Start warming. Press Ctrl-C to stop at any time.",
        discussion: """
            Presets target these CPU die temperatures:
              cozy    \(Int(Preset.cozy.targetCelsius)) °C
              warm    \(Int(Preset.warm.targetCelsius)) °C
              toasty  \(Int(Preset.toasty.targetCelsius)) °C

            Exit codes: 0 finished or stopped by you, 2 refused to start, 3 stopped for safety.
            """
    )

    @Option(name: .shortAndLong, help: "Warmth level: \(Preset.allCases.map(\.rawValue).joined(separator: ", ")).")
    var preset: Preset = .cozy

    @Option(
        name: .shortAndLong,
        help:
            "Custom CPU target in °C (\(Int(SafetyLimits.targetFloor))–\(Int(SafetyLimits.targetCeiling))). Overrides --preset."
    )
    var target: Double?

    @Option(name: .shortAndLong, help: "How long to run, e.g. 45s, 20m, 1h30m (max 2h).")
    var duration: String = "30m"

    @Option(name: .shortAndLong, help: "Worker threads (default: all cores but two).")
    var cores: Int?

    @Flag(help: "Allow running on battery power (still stops below 30%).")
    var allowBattery = false

    @Flag(help: "Allow running while Low Power Mode is on.")
    var allowLowPower = false

    func validate() throws {
        do {
            _ = try SessionDuration.parse(duration)
        } catch {
            throw ValidationError(error.description)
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
        let seconds = try SessionDuration.parse(duration)

        var targetCelsius = preset.targetCelsius
        var label = preset.rawValue
        if let target {
            let (clamped, wasClamped) = SafetyLimits.clampTarget(target)
            if wasClamped {
                terminal.warn(
                    "Target \(Format.celsius(target)) is outside the safe range; using \(Format.celsius(clamped)).")
            }
            targetCelsius = clamped
            label = "custom"
        }

        let workers = cores ?? LoadGenerator.defaultWorkerCount
        let session = HeatSession(
            config: SessionConfig(
                targetCelsius: targetCelsius,
                duration: seconds,
                limits: SafetyLimits(allowBattery: allowBattery, allowLowPowerMode: allowLowPower)
            ),
            temperatures: HIDTemperatureSource(),
            system: ProcessInfoSystemState(),
            power: IOKitPowerProvider(),
            load: LoadGenerator(workerCount: workers)
        )

        if case .abort(let reason) = session.preflight() {
            terminal.error("Not starting: \(reason)")
            throw ExitCode(2)
        }

        terminal.line(
            "Sahara \(label) → \(Format.celsius(targetCelsius)) for \(Format.clock(seconds)) on \(workers) cores. Ctrl-C to stop."
        )

        let interrupt = InterruptMonitor()
        let view = LiveView(terminal: terminal, label: label)
        let summary = session.run(
            shouldStop: { interrupt.isTriggered },
            onTick: { view.render($0) }
        )
        view.finish()
        terminal.line(Format.summary(summary))

        if case .aborted = summary.outcome {
            throw ExitCode(3)
        }
    }
}
