/// A single raw sensor reading.
public struct SensorReading: Sendable, Equatable {
    public let name: String
    public let celsius: Double

    public init(name: String, celsius: Double) {
        self.name = name
        self.celsius = celsius
    }
}

/// Aggregated temperatures relevant to heating decisions.
public struct TemperatureSnapshot: Sendable, Equatable {
    /// Hottest CPU die sensor, or `nil` if no die sensors are available.
    public let cpuMax: Double?
    /// Mean of CPU die sensors, or `nil` if no die sensors are available.
    public let cpuAverage: Double?
    /// Hottest battery sensor, or `nil` if the machine has no battery sensor.
    public let battery: Double?
    /// Every plausible raw reading, for diagnostics.
    public let readings: [SensorReading]

    public init(cpuMax: Double?, cpuAverage: Double?, battery: Double?, readings: [SensorReading] = []) {
        self.cpuMax = cpuMax
        self.cpuAverage = cpuAverage
        self.battery = battery
        self.readings = readings
    }

    /// Valid readings are within a physically plausible range; anything else is a glitch.
    static let plausibleRange: ClosedRange<Double> = 1...150

    /// Builds a snapshot by classifying raw sensor names.
    ///
    /// - CPU die: `PMU tdie*` (M2/M3/M4) and `pACC`/`eACC MTR Temp` (M1).
    /// - Battery: any name containing "battery" (e.g. `gas gauge battery`).
    public init(classifying raw: [SensorReading]) {
        let valid = raw.filter { Self.plausibleRange.contains($0.celsius) }
        let die = valid.filter { Self.isCPUDie($0.name) }.map(\.celsius)
        let battery = valid.filter { $0.name.lowercased().contains("battery") }.map(\.celsius)
        self.init(
            cpuMax: die.max(),
            cpuAverage: die.isEmpty ? nil : die.reduce(0, +) / Double(die.count),
            battery: battery.max(),
            readings: valid
        )
    }

    static func isCPUDie(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.hasPrefix("pmu tdie")
            || ((lower.hasPrefix("pacc") || lower.hasPrefix("eacc")) && lower.contains("mtr temp"))
    }
}

public enum SensorError: Error, Equatable, CustomStringConvertible {
    case unavailable

    public var description: String {
        switch self {
        case .unavailable: "temperature sensors are unavailable"
        }
    }
}

/// Anything that can report the machine's temperatures.
public protocol TemperatureSource: Sendable {
    func read() throws(SensorError) -> TemperatureSnapshot
}
