public enum AbortReason: Sendable, Equatable, CustomStringConvertible {
    case lowPowerMode
    case onBattery
    case lowBattery(percent: Int)
    case thermalPressure(ThermalLevel)
    case cpuTooHot(celsius: Double)
    case batteryTooHot(celsius: Double)
    case sensorFailure
    case chassisSensorUnavailable

    public var description: String {
        switch self {
        case .lowPowerMode:
            "Low Power Mode is on. Turn it off, or pass --allow-low-power."
        case .onBattery:
            "Running on battery. Plug in, or pass --allow-battery."
        case .lowBattery(let percent):
            "Battery is at \(percent)% — too low to spend on heat."
        case .thermalPressure(let level):
            "macOS reports \(level) thermal pressure."
        case .cpuTooHot(let celsius):
            "CPU reached \(Self.format(celsius)) — emergency stop."
        case .batteryTooHot(let celsius):
            "Battery reached \(Self.format(celsius)) — protecting battery health."
        case .sensorFailure:
            "Temperature sensors stopped responding."
        case .chassisSensorUnavailable:
            "Chassis mode needs a battery temperature sensor, and none was found. Use --mode cpu."
        }
    }

    private static func format(_ celsius: Double) -> String {
        "\((celsius * 10).rounded() / 10) °C"
    }
}
