import Foundation
import os
@testable import SaharaCore

/// Replays a script of temperature results; repeats the last one when exhausted.
final class ScriptedTemperatures: TemperatureSource, @unchecked Sendable {
    private let script: OSAllocatedUnfairLock<[Result<TemperatureSnapshot, SensorError>]>

    init(_ script: [Result<TemperatureSnapshot, SensorError>]) {
        self.script = OSAllocatedUnfairLock(initialState: script)
    }

    convenience init(cpu: [Double], battery: Double = 30) {
        self.init(cpu.map { .success(TemperatureSnapshot(cpuMax: $0, cpuAverage: $0, battery: battery)) })
    }

    func read() throws(SensorError) -> TemperatureSnapshot {
        let next = script.withLock { s in s.count > 1 ? s.removeFirst() : s[0] }
        return try next.get()
    }
}

struct FixedSystemState: SystemStateProvider {
    var thermalLevel: ThermalLevel = .nominal
    var isLowPowerModeEnabled = false
}

struct FixedPower: PowerProvider {
    var value = PowerStatus(isOnAC: true, batteryPercent: 100)
    func status() -> PowerStatus { value }
}

/// Clock that advances instantly when asked to sleep.
final class FakeClock: SessionClock, @unchecked Sendable {
    private let time = OSAllocatedUnfairLock(initialState: 0.0)
    func now() -> TimeInterval { time.withLock { $0 } }
    func sleep(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
}

/// Records what the session asked of the load generator.
final class RecordingLoad: LoadSink, @unchecked Sendable {
    struct Log { var started = false; var stopped = false; var duties: [Double] = [] }
    private let log = OSAllocatedUnfairLock(initialState: Log())

    func start() { log.withLock { $0.started = true } }
    func setDuty(_ duty: Double) { log.withLock { $0.duties.append(duty) } }
    func stop() { log.withLock { $0.stopped = true } }

    var snapshot: Log { log.withLock { $0 } }
}
