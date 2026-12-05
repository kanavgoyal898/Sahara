public enum SensorError: Error, Equatable, CustomStringConvertible {
    case unavailable

    public var description: String {
        switch self {
        case .unavailable: "temperature sensors are unavailable"
        }
    }
}
