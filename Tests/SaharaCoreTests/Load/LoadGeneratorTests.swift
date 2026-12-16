import Foundation
import Testing

@testable import SaharaCore

@Suite("Load generator", .serialized)
struct LoadGeneratorTests {
    @Test func startsAndStopsCleanly() {
        let load = LoadGenerator(workerCount: 2, period: 0.02)
        load.start()
        load.setDuty(0.5)
        Thread.sleep(forTimeInterval: 0.1)
        #expect(load.isRunning)

        let begin = Date()
        load.stop()
        #expect(!load.isRunning)
        #expect(Date().timeIntervalSince(begin) < 0.5)
    }

    @Test func watchdogStopsWorkersWhenHeartbeatGoesStale() {
        let load = LoadGenerator(workerCount: 1, period: 0.02, heartbeatTimeout: 0.1)
        load.start()
        load.setDuty(0.2)
        Thread.sleep(forTimeInterval: 0.4)  // no further heartbeats
        #expect(!load.isRunning)
        load.stop()
    }

    @Test func runsAgainAfterTheWatchdogStoppedIt() {
        let load = LoadGenerator(workerCount: 2, period: 0.02, heartbeatTimeout: 0.5)
        load.start()
        #expect(stopsOnItsOwn(load))
        load.stop()
        load.start()
        #expect(load.isRunning)
        // Only live workers can trip the watchdog a second time.
        #expect(stopsOnItsOwn(load))
        load.stop()
    }

    /// Waits, without sending heartbeats, for the workers to stand down. The
    /// limit is generous because CI machines can stall.
    func stopsOnItsOwn(_ load: LoadGenerator) -> Bool {
        let deadline = Date().addingTimeInterval(10)
        while load.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        return !load.isRunning
    }

    @Test func workersRunAtUserInitiatedPriorityByDefault() {
        #expect(LoadGenerator(workerCount: 1).qualityOfService == .userInitiated)
        #expect(LoadGenerator(workerCount: 1, qualityOfService: .utility).qualityOfService == .utility)
    }

    @Test func defaultWorkerCountLeavesHeadroom() {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        #expect(LoadGenerator.defaultWorkerCount == max(1, cores - 2))
    }

    @Test func chassisModeUsesEveryCoreOnThisMac() {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        #expect(HeatMode.chassis.defaultWorkerCount == cores)
        #expect(HeatMode.cpu.defaultWorkerCount == LoadGenerator.defaultWorkerCount)
    }
}
