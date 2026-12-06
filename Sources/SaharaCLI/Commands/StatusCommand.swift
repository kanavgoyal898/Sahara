import ArgumentParser
import Foundation
import SaharaCore

struct StatusCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "status",
        abstract: "Show temperatures, thermal pressure and power, and whether Sahara may run."
    )

    @Flag(name: .shortAndLong, help: "List every raw temperature sensor.")
    var sensors = false

    @Flag(help: "Evaluate readiness as if --allow-battery were passed.")
    var allowBattery = false

    @Flag(help: "Evaluate readiness as if --allow-low-power were passed.")
    var allowLowPower = false

    func run() throws {
        let terminal = Terminal()
        let system = ProcessInfoSystemState()
        let power = IOKitPowerProvider().status()

        let snapshot: TemperatureSnapshot?
        do {
            snapshot = try HIDTemperatureSource().read()
        } catch {
            snapshot = nil
        }

        terminal.line("Sahara status")
        let fans = SMCFanSource().read()
        terminal.line("  CPU die      " + describeCPU(snapshot))
        terminal.line("  Chassis      " + (snapshot?.battery.map { "\(Format.celsius($0)) (battery)" } ?? "n/a"))
        terminal.line("  Fans         " + describeFans(fans))
        terminal.line("  Thermal      \(system.thermalLevel)")
        terminal.line("  Power        " + Format.power(power))
        terminal.line("  Low Power    " + (system.isLowPowerModeEnabled ? "on" : "off"))
        terminal.line(
            "  GPU          "
                + (GPULoadGenerator.usableDeviceName.map { "\($0) (used for heating)" } ?? "none usable (CPU only)"))

        let readings = Readings(
            cpuCelsius: snapshot?.cpuMax,
            batteryCelsius: snapshot?.battery,
            thermalLevel: system.thermalLevel,
            isLowPowerModeEnabled: system.isLowPowerModeEnabled,
            power: power,
            consecutiveSensorFailures: snapshot == nil ? 1 : 0,
            fans: fans
        )
        switch SafetyPolicy(limits: SafetyLimits(allowBattery: allowBattery, allowLowPowerMode: allowLowPower))
            .evaluate(readings)
        {
        case .proceed(let maxDuty, let warning):
            let note = warning.map { " (\($0))" } ?? ""
            terminal.line("  Ready        yes, up to \(Int(maxDuty * 100))% effort\(note)")
            if snapshot?.battery == nil {
                terminal.line("               chassis mode unavailable (no battery sensor); cpu mode only")
            }
        case .abort(let reason):
            terminal.line("  Ready        no — \(reason)")
        }

        if sensors, let snapshot {
            terminal.line("")
            terminal.line("  Sensors")
            for reading in snapshot.readings.sorted(by: {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }) {
                terminal.line(
                    "    \(reading.name.padding(toLength: 24, withPad: " ", startingAt: 0)) \(Format.celsius(reading.celsius))"
                )
            }
        }
    }

    private func describeFans(_ fans: FanStatus?) -> String {
        guard let fans else { return "n/a" }
        guard !fans.fans.isEmpty else { return "none (fanless)" }
        return fans.fans.enumerated().map { index, fan in
            let speed = fan.actual > 0 ? "\(Int(fan.actual.rounded())) rpm" : "off"
            return "\(index + 1): \(speed) (\(Int(fan.minimum))–\(Int(fan.maximum)))"
        }.joined(separator: ", ")
    }

    private func describeCPU(_ snapshot: TemperatureSnapshot?) -> String {
        guard let snapshot else { return "unavailable" }
        guard let max = snapshot.cpuMax, let avg = snapshot.cpuAverage else {
            return "no die sensors (thermal-state-only mode)"
        }
        return "\(Format.celsius(max)) hottest, \(Format.celsius(avg)) average"
    }
}
