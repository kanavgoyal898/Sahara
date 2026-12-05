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
        terminal.line("  CPU die      " + describeCPU(snapshot))
        terminal.line("  Battery      " + (snapshot?.battery.map(Format.celsius) ?? "n/a"))
        terminal.line("  Thermal      \(system.thermalLevel)")
        terminal.line("  Power        " + describePower(power))
        terminal.line("  Low Power    " + (system.isLowPowerModeEnabled ? "on" : "off"))

        let readings = Readings(
            cpuCelsius: snapshot?.cpuMax,
            batteryCelsius: snapshot?.battery,
            thermalLevel: system.thermalLevel,
            isLowPowerModeEnabled: system.isLowPowerModeEnabled,
            power: power,
            consecutiveSensorFailures: snapshot == nil ? 1 : 0
        )
        switch SafetyPolicy(limits: SafetyLimits(allowBattery: allowBattery, allowLowPowerMode: allowLowPower))
            .evaluate(readings)
        {
        case .proceed(let maxDuty, let warning):
            let note = warning.map { " (\($0))" } ?? ""
            terminal.line("  Ready        yes, up to \(Int(maxDuty * 100))% effort\(note)")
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

    private func describeCPU(_ snapshot: TemperatureSnapshot?) -> String {
        guard let snapshot else { return "unavailable" }
        guard let max = snapshot.cpuMax, let avg = snapshot.cpuAverage else {
            return "no die sensors (thermal-state-only mode)"
        }
        return "\(Format.celsius(max)) hottest, \(Format.celsius(avg)) average"
    }

    private func describePower(_ power: PowerStatus) -> String {
        let source = power.isOnAC ? "AC adapter" : "battery"
        guard let percent = power.batteryPercent else { return source }
        return "\(source), \(percent)% charged"
    }
}
