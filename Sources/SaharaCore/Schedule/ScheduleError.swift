/// Why a schedule couldn't be saved or removed.
public enum ScheduleError: Error, Equatable, CustomStringConvertible {
    case launchctlFailed(String)
    /// launchd refused both a replacement and the schedule it was replacing.
    case previousNotReloaded(String)
    case fileSystem(String)

    public var description: String {
        switch self {
        case .launchctlFailed(let output): "launchctl refused the schedule: \(output)"
        case .previousNotReloaded(let output):
            "launchctl refused the schedule: \(output)\n"
                + "The previous one is still saved, but won't run until you next log in."
        case .fileSystem(let reason): "Couldn't update the schedule file: \(reason)"
        }
    }
}
