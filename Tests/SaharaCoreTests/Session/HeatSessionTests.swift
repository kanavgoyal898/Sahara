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
        let control = SessionControl(targetCelsius: 70)
        var ticks = 0
        let summary = makeSession(temps: ScriptedTemperatures(cpu: [50]), load: load).run(
            control: control,
            onTick: { _ in
                ticks += 1
                if ticks == 3 { control.requestStop() }
            }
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

    @Test func pausingDropsLoadToZeroAndResumingRampsUpAgain() {
        let load = RecordingLoad()
        let control = SessionControl(targetCelsius: 80)
        var reports: [TickReport] = []
        _ = makeSession(temps: ScriptedTemperatures(cpu: [40]), duration: 30, load: load).run(
            control: control,
            onTick: { report in
                reports.append(report)
                if reports.count == 10 || reports.count == 15 { control.togglePause() }
            }
        )
        let paused = reports[10..<15]
        #expect(paused.allSatisfy { $0.isPaused && $0.duty == 0 })
        #expect(reports[9].duty > 0.5)
        // After resuming, ramp-up starts from zero again.
        #expect(reports[15].duty <= 0.1 + 1e-9)
        #expect(!reports[15].isPaused)
    }

    @Test func liveTargetChangesAreAppliedAndClamped() {
        let control = SessionControl(targetCelsius: 60)
        var targets: [Double] = []
        _ = makeSession(temps: ScriptedTemperatures(cpu: [50]), duration: 5).run(
            control: control,
            onTick: { report in
                targets.append(report.target)
                control.adjustTarget(by: 20)
            }
        )
        #expect(targets.first == 60)
        #expect(targets.dropFirst().first == 80)
        #expect(targets.last == SafetyLimits.targetCeiling)
    }

    @Test func safetyStillAppliesWhilePaused() {
        let control = SessionControl(targetCelsius: 70)
        control.togglePause()
        let summary = makeSession(temps: ScriptedTemperatures(cpu: [60, 97])).run(control: control)
        #expect(summary.outcome == .aborted(.cpuTooHot(celsius: 97)))
    }

    @Test func pausedTimeDoesNotLowerAverageEffort() {
        let control = SessionControl(targetCelsius: 80)
        var ticks = 0
        var heatingDuties: [Double] = []
        let summary = makeSession(temps: ScriptedTemperatures(cpu: [40]), duration: 20).run(
            control: control,
            onTick: { report in
                ticks += 1
                if !report.isPaused { heatingDuties.append(report.duty) }
                if ticks == 10 { control.togglePause() }
            }
        )
        let expected = heatingDuties.reduce(0, +) / Double(heatingDuties.count)
        #expect(abs(summary.averageDuty - expected) < 1e-9)
        #expect(summary.averageDuty > 0.4)
    }

    @Test func aLongGapBetweenTicksDoesNotBypassTheRampLimit() {
        let clock = FakeClock()
        var duties: [Double] = []
        let session = HeatSession(
            config: SessionConfig(targetCelsius: 80, duration: 1_000),
            temperatures: ScriptedTemperatures(cpu: [40]), system: FixedSystemState(), power: FixedPower(),
            load: RecordingLoad(), clock: clock)
        _ = session.run(onTick: {
            duties.append($0.duty)
            if duties.count == 2 { clock.sleep(600) }  // Suspended, or the Mac was asleep.
        })
        let step = HeatController().maxRampPerSecond * HeatSession.maximumTicksPerStep
        #expect(duties[2] <= duties[1] + step + 1e-9)
        #expect(duties[2] < 1)
    }

    @Test func restartsALoadWhoseWatchdogTripped() {
        let load = RecordingLoad(tripsAfter: 20)
        let session = HeatSession(
            config: SessionConfig(targetCelsius: 80, duration: 40),
            temperatures: ScriptedTemperatures(cpu: [40]), system: FixedSystemState(), power: FixedPower(),
            load: load, clock: FakeClock())
        let summary = session.run()
        let log = load.snapshot
        #expect(summary.outcome == .completed)
        #expect(log.starts == 2)  // Restarted once, not on every tick.
        #expect(log.duties[19] == 1)
        #expect(log.duties[20] <= HeatController().maxRampPerSecond + 1e-9)  // Ramps up from zero again.
        #expect(log.duties[35] == 1)
    }

    @Test func doesNotRestartALoadThatFailedForGood() {
        let load = RecordingLoad(hasFailed: true)
        let session = HeatSession(
            config: SessionConfig(targetCelsius: 80, duration: 10),
            temperatures: ScriptedTemperatures(cpu: [40]), system: FixedSystemState(), power: FixedPower(),
            load: load, clock: FakeClock())
        _ = session.run()
        #expect(load.snapshot.starts == 1)
    }
}
