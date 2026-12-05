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
