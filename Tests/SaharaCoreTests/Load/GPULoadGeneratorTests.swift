import Foundation
import Metal
import Testing

@testable import SaharaCore

@Suite("GPU load generator", .serialized, .enabled(if: GPULoadGenerator.usableDeviceName != nil, "needs a Metal GPU"))
struct GPULoadGeneratorTests {
    @Test func runsBatchesAndStopsCleanly() throws {
        let load = try #require(GPULoadGenerator(period: 0.02))
        load.start()
        // The first batch includes one-time setup, which a virtual GPU (as on
        // CI) can take well over a second to finish.
        let deadline = Date().addingTimeInterval(10)
        while load.completedBatches == 0 && Date() < deadline {
            load.setDuty(0.5)
            Thread.sleep(forTimeInterval: 0.05)
        }
        #expect(load.isRunning)
        #expect(load.completedBatches > 0)

        let begin = Date()
        load.stop()
        #expect(!load.isRunning)
        #expect(Date().timeIntervalSince(begin) < 0.5)
    }

    @Test func zeroDutyDoesNoWork() throws {
        let load = try #require(GPULoadGenerator(period: 0.02))
        load.start()
        load.setDuty(0)
        Thread.sleep(forTimeInterval: 0.2)
        #expect(load.completedBatches == 0)
        load.stop()
    }

    @Test func watchdogStopsTheGPUWhenHeartbeatGoesStale() throws {
        let load = try #require(GPULoadGenerator(period: 0.02, heartbeatTimeout: 0.1))
        load.start()
        load.setDuty(0.2)
        Thread.sleep(forTimeInterval: 0.4)  // No further heartbeats.
        #expect(!load.isRunning)
        load.stop()
    }

    @Test func reportsNoFailureWhenHealthy() throws {
        let load = try #require(GPULoadGenerator(period: 0.02))
        load.start()
        load.setDuty(1)
        Thread.sleep(forTimeInterval: 0.1)
        load.stop()
        #expect(!load.hasFailed)
    }
}
