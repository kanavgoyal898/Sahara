import Testing

@testable import SaharaCore

@Suite("Composite load")
struct CompositeLoadTests {
    @Test func forwardsEveryCallToEveryPart() {
        let cpu = RecordingLoad()
        let gpu = RecordingLoad()
        let load = CompositeLoad([cpu, gpu])
        load.start()
        load.setDuty(0.4)
        load.setDuty(0.7)
        load.stop()
        for part in [cpu, gpu] {
            #expect(part.snapshot.started && part.snapshot.stopped)
            #expect(part.snapshot.duties == [0.4, 0.7])
        }
    }
}
