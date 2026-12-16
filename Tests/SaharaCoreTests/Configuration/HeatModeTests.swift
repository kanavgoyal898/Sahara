import Testing

@testable import SaharaCore

@Suite("Heat mode")
struct HeatModeTests {
    func readings(battery: Double?) -> Readings {
        Readings(
            cpuCelsius: 50, batteryCelsius: battery, thermalLevel: .nominal, isLowPowerModeEnabled: false,
            power: PowerStatus(isOnAC: true, batteryPercent: 100))
    }

    @Test func warmsTheCaseWhenThereIsABatterySensor() {
        #expect(HeatMode.suited(to: readings(battery: 22)) == .chassis)
    }

    @Test func steersByTheCPUWithoutABatterySensor() {
        #expect(HeatMode.suited(to: readings(battery: nil)) == .cpu)
    }

    @Test func detectsWhatThisMacCanSteerBy() {
        #expect(HeatMode.detect(from: ScriptedTemperatures(cpu: [50])) == .chassis)
        let desktop = TemperatureSnapshot(cpuMax: 50, cpuAverage: 50, battery: nil)
        #expect(HeatMode.detect(from: ScriptedTemperatures([.success(desktop)])) == .cpu)
        // Unknown: assume a MacBook.
        #expect(HeatMode.detect(from: ScriptedTemperatures([.failure(.unavailable)])) == .chassis)
    }
}
