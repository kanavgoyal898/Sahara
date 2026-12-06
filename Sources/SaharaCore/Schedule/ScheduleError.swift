/// Why a schedule couldn't be saved or removed.
public enum ScheduleError: Error, Equatable, CustomStringConvertible {
    case launchctlFailed(String)
    case fileSystem(String)

    public var description: String {
        switch self {
        case .launchctlFailed(let output): "launchctl refused the schedule: \(output)"
        case .fileSystem(let reason): "Couldn't update the schedule file: \(reason)"
        }
    }
}
