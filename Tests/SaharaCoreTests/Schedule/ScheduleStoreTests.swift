import Foundation
import Testing

@testable import SaharaCore

@Suite("Schedule store")
struct ScheduleStoreTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("sahara-tests-\(UUID().uuidString)")

    func store(_ services: RecordingServices) -> ScheduleStore {
        ScheduleStore(
            agentsDirectory: root.appendingPathComponent("LaunchAgents"),
            logDirectory: root.appendingPathComponent("Logs"), services: services)
    }

    func at(_ hour: Int, _ minute: Int = 0) -> ClockTime { ClockTime.at(hour, minute) }

    @Test func addWritesAndLoadsTheJob() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let services = RecordingServices()
        let store = store(services)
        let schedule = WarmupSchedule(start: at(8), days: .weekdays)
        try store.add(schedule, executable: "/usr/local/bin/sahara")

        #expect(FileManager.default.fileExists(atPath: store.fileURL(for: schedule).path))
        #expect(FileManager.default.fileExists(atPath: store.logDirectory.path))
        #expect(services.snapshot.loaded == [schedule.label + ".plist"])
        #expect(store.list() == [schedule])
        #expect(store.entries().first?.executable == "/usr/local/bin/sahara")
    }

    @Test func addingTheSameSlotReplacesIt() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let services = RecordingServices()
        let store = store(services)
        try store.add(WarmupSchedule(start: at(8), preset: .cozy), executable: "/s")
        try store.add(WarmupSchedule(start: at(8), preset: .toasty), executable: "/s")
        #expect(store.list().map(\.preset) == [.toasty])
        #expect(services.snapshot.unloaded.count == 2)  // Unloaded before each (re)load.
    }

    @Test func listsEarliestFirstAndIgnoresOtherFiles() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = store(RecordingServices())
        try store.add(WarmupSchedule(start: at(19)), executable: "/s")
        try store.add(WarmupSchedule(start: at(7, 30)), executable: "/s")
        try Data("x".utf8).write(to: store.agentsDirectory.appendingPathComponent("com.example.other.plist"))
        #expect(store.list().map(\.start) == [at(7, 30), at(19)])
    }

    @Test func failedLoadLeavesNoFileBehind() {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = store(RecordingServices(failLoads: true))
        let schedule = WarmupSchedule(start: at(8))
        #expect(throws: ScheduleError.self) { try store.add(schedule, executable: "/s") }
        #expect(!FileManager.default.fileExists(atPath: store.fileURL(for: schedule).path))
        #expect(store.list().isEmpty)
    }

    @Test func failedReplacementKeepsAndReloadsTheOldSchedule() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let services = RecordingServices(failingAttempts: 2...2)
        let store = store(services)
        let old = WarmupSchedule(start: at(8), preset: .cozy)
        try store.add(old, executable: "/s")
        let before = try Data(contentsOf: store.fileURL(for: old))

        #expect(throws: ScheduleError.self) {
            try store.add(WarmupSchedule(start: at(8), preset: .toasty), executable: "/s")
        }
        #expect(try Data(contentsOf: store.fileURL(for: old)) == before)
        #expect(store.list() == [old])
        #expect(services.snapshot.loaded.count == 2)  // The first add, then the old one put back.
    }

    @Test func saysSoWhenTheOldScheduleCannotBeReloadedEither() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = store(RecordingServices(failingAttempts: 2...3))
        let old = WarmupSchedule(start: at(8), preset: .cozy)
        try store.add(old, executable: "/s")
        #expect(throws: ScheduleError.previousNotReloaded("Bootstrap failed: 5: Input/output error")) {
            try store.add(WarmupSchedule(start: at(8), preset: .toasty), executable: "/s")
        }
        #expect(store.list() == [old])
    }

    @Test func failedMigrationKeepsTheLegacyJob() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = store(RecordingServices(failLoads: true))
        let schedule = WarmupSchedule(start: at(8))
        let legacy = try writeLegacyJob(for: schedule, in: store)

        #expect(store.migrateLegacyJobs() == 0)
        #expect(try Data(contentsOf: store.fileURL(for: schedule)) == legacy)  // Still there for the next run.
    }

    /// Writes a job file as v0.4.0 did, with --mode, and returns its contents.
    func writeLegacyJob(for schedule: WarmupSchedule, in store: ScheduleStore) throws -> Data {
        var plist = LaunchAgent.propertyList(for: schedule, executable: "/s", logFile: "/l")
        plist["ProgramArguments"] = ["/s", "start", "--no-interactive", "--mode", "chassis", "--preset", "cozy"]
        let data = try LaunchAgent.encode(plist)
        try FileManager.default.createDirectory(at: store.agentsDirectory, withIntermediateDirectories: true)
        try data.write(to: store.fileURL(for: schedule))
        return data
    }

    @Test func removeUnloadsAndDeletes() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let services = RecordingServices()
        let store = store(services)
        let keep = WarmupSchedule(start: at(7))
        let drop = WarmupSchedule(start: at(8))
        try store.add(keep, executable: "/s")
        try store.add(drop, executable: "/s")
        try store.remove([drop])
        #expect(store.list() == [keep])
        #expect(services.snapshot.unloaded.last == drop.label)
    }

    @Test func migratesSchedulesThatStillPassMode() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let services = RecordingServices()
        let store = store(services)
        let schedule = WarmupSchedule(start: at(8), days: .weekdays, preset: .warm)
        // A job file as v0.4.0 wrote it, with --mode.
        var plist = LaunchAgent.propertyList(for: schedule, executable: "/opt/homebrew/bin/sahara", logFile: "/l")
        plist["ProgramArguments"] = [
            "/opt/homebrew/bin/sahara", "start", "--no-interactive", "--mode", "chassis", "--preset", "warm",
            "--duration", "45m",
        ]
        try FileManager.default.createDirectory(at: store.agentsDirectory, withIntermediateDirectories: true)
        try LaunchAgent.encode(plist).write(to: store.fileURL(for: schedule))

        #expect(store.migrateLegacyJobs() == 1)
        let data = try Data(contentsOf: store.fileURL(for: schedule))
        #expect(!LaunchAgent.hasLegacyArguments(data))
        #expect(LaunchAgent.executable(in: data) == "/opt/homebrew/bin/sahara")  // Keeps its program.
        #expect(store.list() == [schedule])
        #expect(services.snapshot.loaded == [schedule.label + ".plist"])
        #expect(store.migrateLegacyJobs() == 0)  // Nothing left to do.
    }

    @Test func listIsEmptyWithoutADirectory() {
        #expect(store(RecordingServices()).list().isEmpty)
    }

    @Test func listsTargetsForTheModeThisMacUses() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = store(RecordingServices())
        let schedule = WarmupSchedule(start: at(8), mode: .cpu, preset: .cozy)
        try store.add(schedule, executable: "/s")
        #expect(store.list(mode: .cpu) == [schedule])
        #expect(store.list(mode: .cpu).first?.targetCelsius == Preset.cozy.target(for: .cpu))
    }
}
