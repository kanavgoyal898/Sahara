import Testing

@testable import SaharaCore

@Suite("Split load")
struct SplitLoadTests {
    @Test func gpuFillsFirstThenTheCPU() {
        let split = { SplitLoad.duties(for: $0, gpuShare: 0.4) }
        #expect(split(0) == (0, 0))
        #expect(split(0.2) == (0, 0.5))
        #expect(split(0.4) == (0, 1))
        #expect(abs(split(0.7).cpu - 0.5) < 1e-9 && split(0.7).gpu == 1)
        #expect(split(1) == (1, 1))
    }

    @Test func clampsEffortAndHandlesEdgeShares() {
        #expect(SplitLoad.duties(for: 1.5, gpuShare: 0.4) == (1, 1))
        #expect(SplitLoad.duties(for: -1, gpuShare: 0.4) == (0, 0))
        #expect(SplitLoad.duties(for: 0.3, gpuShare: 0) == (0.3, 0))
        #expect(SplitLoad.duties(for: 0.3, gpuShare: 1) == (0, 0.3))
    }

    @Test func gpuStaysAtFullWhileTheCPUEasesOff() {
        for effort in stride(from: 0.4, through: 1, by: 0.05) {
            #expect(SplitLoad.duties(for: effort, gpuShare: 0.4).gpu == 1)
        }
    }

    @Test func forwardsLifecycleAndRefreshesBothParts() {
        let cpu = RecordingLoad()
        let gpu = RecordingLoad()
        let load = SplitLoad(cpu: cpu, gpu: gpu, gpuShare: 0.4)
        load.start()
        load.setDuty(0.2)
        load.setDuty(1)
        load.stop()
        #expect(cpu.snapshot.started && cpu.snapshot.stopped)
        #expect(gpu.snapshot.started && gpu.snapshot.stopped)
        #expect(cpu.snapshot.duties == [0, 1])
        #expect(gpu.snapshot.duties == [0.5, 1])
    }

    @Test func theCPUTakesOverWhenTheGPUHasFailed() {
        let cpu = RecordingLoad()
        let load = SplitLoad(cpu: cpu, gpu: RecordingLoad(hasFailed: true), gpuShare: 0.4)
        load.start()
        load.setDuty(0.3)
        load.setDuty(1)
        #expect(cpu.snapshot.duties == [0.3, 1])
        #expect(load.isRunning)  // A failed GPU can't be restarted, so it doesn't count.
    }

    @Test func isNotRunningOnceEitherPartHasStoppedWithoutFailing() {
        let gpu = RecordingLoad(tripsAfter: 1)
        let load = SplitLoad(cpu: RecordingLoad(), gpu: gpu, gpuShare: 0.4)
        #expect(!load.isRunning)
        load.start()
        #expect(load.isRunning)
        load.setDuty(0.5)
        #expect(!load.isRunning)
    }
}
