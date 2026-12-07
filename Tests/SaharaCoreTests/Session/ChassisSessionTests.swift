import Testing

@testable import SaharaCore

@Suite("Chassis mode session")
struct ChassisSessionTests {
    func snapshot(cpu: Double, battery: Double?) -> Result<TemperatureSnapshot, SensorError> {
        .success(TemperatureSnapshot(cpuMax: cpu, cpuAverage: cpu, battery: battery))
    }

    func session(
        temps: [Result<TemperatureSnapshot, SensorError>], fans: [Double] = [0], target: Double = 34,
        duration: Double = 60, load: RecordingLoad = RecordingLoad(),
        fanLoadThreshold: Double = ChassisController.defaultFanLoadThreshold
    ) -> HeatSession {
        HeatSession(
            config: SessionConfig(
                mode: .chassis, targetCelsius: target, duration: duration, fanLoadThreshold: fanLoadThreshold),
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

    @Test func busyFansLowerTheAimAndExplainWhy() {
        var reports: [TickReport] = []
        _ = session(temps: [snapshot(cpu: 70, battery: 30)], fans: [0.95], duration: 20).run(onTick: {
            reports.append($0)
        })
        #expect(reports.last!.aimCelsius < reports.first!.aimCelsius)
        #expect(reports.allSatisfy { $0.warning?.contains("fans are up") == true })
    }

    @Test func loudFansAreToleratedUnlessQuiet() {
        func aims(threshold: Double) -> [Double] {
            var aims: [Double] = []
            _ = session(
                temps: [snapshot(cpu: 70, battery: 30)], fans: [0.6], duration: 20, fanLoadThreshold: threshold
            ).run(onTick: { aims.append($0.aimCelsius) })
            return aims
        }
        let loud = aims(threshold: ChassisController.defaultFanLoadThreshold)
        let quiet = aims(threshold: ChassisController.quietFanLoadThreshold)
        #expect(loud.last! > loud.first!)  // Fans at 60% don't hold it back by default.
        #expect(quiet.last! < quiet.first!)  // With --quiet they do.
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
}
