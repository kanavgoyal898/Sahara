import Testing

@testable import SaharaCore

@Suite("Heat session")
struct HeatSessionTests {
    func makeSession(
        temps: ScriptedTemperatures,
        system: FixedSystemState = FixedSystemState(),
        power: FixedPower = FixedPower(),
        target: Double = 70,
        duration: Double = 60,
        load: RecordingLoad = RecordingLoad()
    ) -> HeatSession {
        HeatSession(
            config: SessionConfig(targetCelsius: target, duration: duration),
            temperatures: temps, system: system, power: power, load: load, clock: FakeClock())
    }

    @Test func runsForTheRequestedDurationThenStopsLoad() {
        let load = RecordingLoad()
        let session = makeSession(temps: ScriptedTemperatures(cpu: [50]), duration: 30, load: load)
        let summary = session.run()
        #expect(summary.outcome == .completed)
        #expect(abs(summary.elapsed - 30) < 1.01)
        #expect(load.snapshot.started)
        #expect(load.snapshot.stopped)
        #expect(load.snapshot.duties.last == 0)
    }

    @Test func abortsAndZeroesLoadWhenCPUOverheats() {
        let load = RecordingLoad()
        let temps = ScriptedTemperatures(cpu: [60, 70, 80, 96, 60])
        let summary = makeSession(temps: temps, load: load).run()
        #expect(summary.outcome == .aborted(.cpuTooHot(celsius: 96)))
        #expect(summary.peakCelsius == 96)
        #expect(load.snapshot.duties.last == 0)
        #expect(load.snapshot.stopped)
    }

    @Test func abortsAfterThreeConsecutiveSensorFailures() {
        let ok = TemperatureSnapshot(cpuMax: 50, cpuAverage: 50, battery: 30)
        let temps = ScriptedTemperatures([
            .success(ok), .failure(.unavailable), .failure(.unavailable), .failure(.unavailable),
        ])
        var dutiesDuringFailure: [Double] = []
        let summary = makeSession(temps: temps).run(onTick: { report in
            if report.readings.cpuCelsius == nil { dutiesDuringFailure.append(report.duty) }
        })
        #expect(summary.outcome == .aborted(.sensorFailure))
        #expect(dutiesDuringFailure.allSatisfy { $0 <= 0.4 })
    }

    @Test func recoversSensorFailureCountAfterSuccess() {
        let ok = TemperatureSnapshot(cpuMax: 50, cpuAverage: 50, battery: 30)
        let temps = ScriptedTemperatures([
            .failure(.unavailable), .failure(.unavailable), .success(ok),
            .failure(.unavailable), .failure(.unavailable), .success(ok),
        ])
        #expect(makeSession(temps: temps, duration: 20).run().outcome == .completed)
    }

    @Test func stopsPromptlyWhenInterrupted() {
        let load = RecordingLoad()
        var ticks = 0
        let summary = makeSession(temps: ScriptedTemperatures(cpu: [50]), load: load).run(
            shouldStop: { ticks >= 3 },
            onTick: { _ in ticks += 1 }
        )
        #expect(summary.outcome == .interrupted)
        #expect(ticks == 3)
        #expect(load.snapshot.stopped)
    }

    @Test func neverExceedsFairCapUnderThermalPressure() {
        let load = RecordingLoad()
        let session = makeSession(
            temps: ScriptedTemperatures(cpu: [40]), system: FixedSystemState(thermalLevel: .fair), load: load)
        _ = session.run()
        #expect(load.snapshot.duties.allSatisfy { $0 <= 0.3 })
        #expect(load.snapshot.duties.contains(0.3))
    }

    @Test func preflightRefusesOnBatteryWithoutGeneratingLoad() {
        let load = RecordingLoad()
        let session = makeSession(
            temps: ScriptedTemperatures(cpu: [40]),
            power: FixedPower(value: PowerStatus(isOnAC: false, batteryPercent: 80)),
            load: load)
        #expect(session.preflight() == .abort(.onBattery))
        #expect(!load.snapshot.started)
    }

    @Test func configClampsTargetAndDuration() {
        let config = SessionConfig(targetCelsius: 200, duration: 99_999)
        #expect(config.targetCelsius == SafetyLimits.targetCeiling)
        #expect(config.duration == SessionDuration.maximum)
    }
}
