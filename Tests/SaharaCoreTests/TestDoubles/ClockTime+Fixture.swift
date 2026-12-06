@testable import SaharaCore

extension ClockTime {
    /// A known-valid time for tests.
    static func at(_ hour: Int, _ minute: Int = 0) -> ClockTime {
        guard let time = ClockTime(hour: hour, minute: minute) else {
            preconditionFailure("invalid test time \(hour):\(minute)")
        }
        return time
    }
}
