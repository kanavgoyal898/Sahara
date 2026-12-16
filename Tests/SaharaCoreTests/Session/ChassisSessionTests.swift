import Testing

@testable import SaharaCore

@Suite("Chassis mode session")
struct ChassisSessionTests {
    func snapshot(cpu: Double, battery: Double?) -> Result<TemperatureSnapshot, SensorError> {
        .success(TemperatureSnapshot(cpuMax: cpu, cpuAverage: cpu, battery: battery))
    }

    func session(
        temps: [Result<TemperatureSnapshot, SensorError>], fans: [Double] = [0], target: Double = 34,
        duration: Double = 60, load: RecordingLoad = RecordingLoad()
    ) -> HeatSession {
        HeatSession(
            config: SessionConfig(mode: .chassis, targetCelsius: target, duration: duration),
            temperatures: ScriptedTemperatures(temps), system: FixedSystemState(), power: FixedPower(),
            fans: ScriptedFans(loads: fans), load: load, clock: FakeClock())
    }

    @Test func aimRisesWhileTheChassisIsBelowTarget() {
        var aims: [Double] = []
        _ = session(temps: [snapshot(cpu: 60, battery: 30)]).run(onTick: { aims.append($0.aimCelsius) })
        #expect(aims.count > 10)
        #expect(aims == aims.sorted())
        #expect(aims.last ?? 0 > aims.first ?? 0)
        #expect(aims.allSatisfy { (55...82).contains($0) })
    }

    @Test func busyFansCapEffortAndExplainWhy() {
        var reports: [TickReport] = []
        _ = session(temps: [snapshot(cpu: 70, battery: 30)], fans: [0.95], duration: 20).run(onTick: {
            reports.append($0)
        })
        #expect(reports.allSatisfy { $0.maxDuty < 1 && $0.duty <= $0.maxDuty })
        #expect(reports.last!.maxDuty < reports.first!.maxDuty)
        #expect(reports.allSatisfy { $0.aimCelsius == reports.first!.aimCelsius })
        #expect(reports.allSatisfy { $0.warning?.contains("fans are up") == true })
    }

    @Test func easesOffOnceFansPassFortyFivePercent() {
        func run(fanLoad: Double) -> [TickReport] {
            var reports: [TickReport] = []
            _ = session(temps: [snapshot(cpu: 70, battery: 30)], fans: [fanLoad], duration: 20).run(onTick: {
                reports.append($0)
            })
            return reports
        }
        let calm = run(fanLoad: 0.4)
        let busy = run(fanLoad: 0.6)
        // Below 45% the aim keeps rising and effort isn't capped.
        #expect(calm.last!.aimCelsius > calm.first!.aimCelsius)
        #expect(calm.allSatisfy { $0.maxDuty == 1 })
        // Above it, the aim holds and effort is capped.
        #expect(busy.last!.aimCelsius == busy.first!.aimCelsius)
        #expect(busy.allSatisfy { $0.maxDuty < 1 })
    }

    @Test func pauseFreezesTheFanCap() {
        let control = SessionControl(targetCelsius: 34, mode: .chassis)
        var caps: [Double] = []
        _ = session(temps: [snapshot(cpu: 70, battery: 30)], fans: [0.95], duration: 20).run(
            control: control,
            onTick: {
                caps.append($0.maxDuty)
                if caps.count == 5 { _ = control.togglePause() }
            })
        #expect(caps.count > 10)
        #expect(Set(caps.dropFirst(5)).count == 1)
    }

    @Test func refusesToStartWithoutABatterySensor() {
        let load = RecordingLoad()
        let session = session(temps: [snapshot(cpu: 60, battery: nil)], load: load)
        #expect(session.preflight() == .abort(.chassisSensorUnavailable))
        #expect(!load.snapshot.started)
    }

    @Test func batteryEmergencyStopStillApplies() {
        let summary = session(temps: [snapshot(cpu: 60, battery: 33), snapshot(cpu: 60, battery: 40)]).run()
        #expect(summary.outcome == .aborted(.batteryTooHot(celsius: 40)))
    }

    @Test func stopsWhenTheBatteryReadingDisappears() {
        let load = RecordingLoad()
        let summary = session(
            temps: [snapshot(cpu: 60, battery: 30), snapshot(cpu: 60, battery: nil)], load: load
        ).run()
        #expect(summary.outcome == .aborted(.sensorFailure))
        #expect(summary.elapsed < 5)  // One good tick, then three without a reading.
        #expect(load.snapshot.stopped)
    }

    @Test func aBriefGapInBatteryReadingsIsTolerated() {
        let summary = session(
            temps: [
                snapshot(cpu: 60, battery: 30), snapshot(cpu: 60, battery: nil), snapshot(cpu: 60, battery: nil),
                snapshot(cpu: 60, battery: 30),
            ], duration: 20
        ).run()
        #expect(summary.outcome == .completed)
    }

    @Test func doesNotHeatACaseThatIsAlreadyTooWarm() {
        let load = RecordingLoad()
        // The CPU is cool enough that its own controller would heat.
        let summary = session(temps: [snapshot(cpu: 45, battery: 37)], target: 32, load: load).run()
        #expect(summary.outcome == .completed)
        #expect(load.snapshot.duties.count > 10)
        #expect(load.snapshot.duties.allSatisfy { $0 == 0 })
    }

    @Test func clampsTargetsToTheChassisRange() {
        #expect(SessionConfig(mode: .chassis, targetCelsius: 50).targetCelsius == SafetyLimits.chassisTargetCeiling)
        #expect(SessionControl(targetCelsius: 50, mode: .chassis).targetCelsius == SafetyLimits.chassisTargetCeiling)
        let control = SessionControl(targetCelsius: 36, mode: .chassis)
        #expect(control.adjustTarget(by: 5) == SafetyLimits.chassisTargetCeiling)
    }

    @Test func summaryReportsChassisTemperatures() {
        let summary = session(
            temps: [snapshot(cpu: 60, battery: 30), snapshot(cpu: 65, battery: 31), snapshot(cpu: 66, battery: 32)],
            duration: 5
        ).run()
        #expect(summary.mode == .chassis)
        #expect(summary.startChassisCelsius == 30)
        #expect(summary.endChassisCelsius == 32)
    }

    @Test func defaultsToALongerSession() {
        #expect(SessionConfig(mode: .chassis, targetCelsius: 34).duration == 45 * 60)
        #expect(SessionConfig(mode: .cpu, targetCelsius: 70).duration == 30 * 60)
    }

    @Test func oneFailedReadAtStartDoesNotHideTheBatterySensor() {
        let readings = session(temps: [.failure(.unavailable), snapshot(cpu: 60, battery: 30)]).sampleForStart()
        #expect(HeatMode.suited(to: readings) == .chassis)
        #expect(readings.consecutiveSensorFailures == 0)
    }

    @Test func oneReadWithoutTheBatteryAtStartDoesNotHideItsSensor() {
        // As `sahara start` probes: in cpu mode, before it knows which to use.
        let probe = HeatSession(
            config: SessionConfig(mode: .cpu, targetCelsius: 65),
            temperatures: ScriptedTemperatures([snapshot(cpu: 60, battery: nil), snapshot(cpu: 60, battery: 30)]),
            system: FixedSystemState(), power: FixedPower(), load: RecordingLoad(), clock: FakeClock())
        #expect(HeatMode.suited(to: probe.sampleForStart()) == .chassis)
    }

    @Test func preflightRetriesAFailedRead() {
        let session = session(temps: [.failure(.unavailable), snapshot(cpu: 60, battery: 30)])
        #expect(session.preflight() == .proceed(maxDuty: 1, warning: nil))
    }

    @Test func refusesToStartWhenEveryReadFails() {
        let readings = session(temps: [.failure(.unavailable)]).sampleForStart()
        #expect(SafetyPolicy().evaluate(readings) == .abort(.sensorFailure))
    }
}
