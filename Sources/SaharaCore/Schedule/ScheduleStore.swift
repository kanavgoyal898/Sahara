import Foundation

/// Saves warm-up schedules as per-user launchd jobs in `~/Library/LaunchAgents`.
public struct ScheduleStore: Sendable {
    public let agentsDirectory: URL
    public let logDirectory: URL
    public let services: any ServiceManager

    public init(agentsDirectory: URL, logDirectory: URL, services: any ServiceManager) {
        self.agentsDirectory = agentsDirectory
        self.logDirectory = logDirectory
        self.services = services
    }

    /// The real locations, managed by launchd.
    public static func standard() -> ScheduleStore {
        let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        return ScheduleStore(
            agentsDirectory: library.appendingPathComponent("LaunchAgents"),
            logDirectory: library.appendingPathComponent("Logs/Sahara"),
            services: Launchctl()
        )
    }

    public func fileURL(for schedule: WarmupSchedule) -> URL {
        agentsDirectory.appendingPathComponent(schedule.label + ".plist")
    }

    public func logURL(for schedule: WarmupSchedule) -> URL {
        let name = schedule.label.dropFirst(WarmupSchedule.labelPrefix.count)
        return logDirectory.appendingPathComponent("warmup-\(name).log")
    }

    /// Saves and loads `schedule`, replacing any schedule with the same start time and days.
    /// If launchd refuses it, the schedule it would have replaced is put back.
    public func add(_ schedule: WarmupSchedule, executable: String) throws(ScheduleError) {
        let url = fileURL(for: schedule)
        let plist = LaunchAgent.propertyList(
            for: schedule, executable: executable, logFile: logURL(for: schedule).path)
        let previous: Data?
        do {
            previous = FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil
            try FileManager.default.createDirectory(at: agentsDirectory, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: logDirectory, withIntermediateDirectories: true)
            try LaunchAgent.encode(plist).write(to: url, options: .atomic)
        } catch {
            throw .fileSystem(error.localizedDescription)
        }
        services.unload(label: schedule.label)
        do {
            try services.load(plistAt: url)
        } catch {
            if let previous {
                do {
                    try previous.write(to: url, options: .atomic)
                } catch {
                    throw .fileSystem(error.localizedDescription)
                }
                do {
                    try services.load(plistAt: url)
                } catch {
                    // Say, over SSH with nobody logged in. launchd loads the
                    // file at the next login.
                    guard case .launchctlFailed(let output) = error else { throw error }
                    throw .previousNotReloaded(output)
                }
            } else {
                // Don't leave a job file behind that launchd never accepted.
                try? FileManager.default.removeItem(at: url)
            }
            throw error
        }
    }

    /// Sahara's schedules, earliest first. `mode` is what this Mac steers by: a
    /// job doesn't store it, and preset targets depend on it.
    public func list(mode: HeatMode = .chassis) -> [WarmupSchedule] {
        entries(mode: mode).map(\.schedule)
    }

    /// Sahara's schedules with the program each one runs, earliest first.
    public func entries(mode: HeatMode = .chassis) -> [(schedule: WarmupSchedule, executable: String?)] {
        let files =
            (try? FileManager.default.contentsOfDirectory(at: agentsDirectory, includingPropertiesForKeys: nil)) ?? []
        return
            files
            .filter { $0.lastPathComponent.hasPrefix(WarmupSchedule.labelPrefix) && $0.pathExtension == "plist" }
            .compactMap { url -> (WarmupSchedule, String?)? in
                guard let data = try? Data(contentsOf: url), let schedule = LaunchAgent.decode(data, mode: mode) else {
                    return nil
                }
                return (schedule, LaunchAgent.executable(in: data))
            }
            .sorted { ($0.0.start, $0.0.days.slug) < ($1.0.start, $1.0.days.slug) }
    }

    /// Rewrites schedules saved by v0.4.0, which passed a `--mode` option that
    /// `sahara start` no longer accepts, so they don't fail when they fire.
    /// Each keeps the program path it already had. Returns how many changed.
    @discardableResult
    public func migrateLegacyJobs() -> Int {
        var migrated = 0
        for (schedule, executable) in entries() {
            guard let executable,
                let data = try? Data(contentsOf: fileURL(for: schedule)),
                LaunchAgent.hasLegacyArguments(data)
            else { continue }
            do {
                try add(schedule, executable: executable)
                migrated += 1
            } catch {
                continue  // Leave it for the next run rather than fail the command.
            }
        }
        return migrated
    }

    /// Unloads and deletes `schedules`.
    public func remove(_ schedules: [WarmupSchedule]) throws(ScheduleError) {
        for schedule in schedules {
            services.unload(label: schedule.label)
            do {
                try FileManager.default.removeItem(at: fileURL(for: schedule))
            } catch {
                throw .fileSystem(error.localizedDescription)
            }
        }
    }
}
