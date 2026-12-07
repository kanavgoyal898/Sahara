/// Aggregated temperatures relevant to heating decisions.
public struct TemperatureSnapshot: Sendable, Equatable {
    /// Hottest chip die sensor (CPU or GPU), or `nil` if no die sensors are
    /// available. Sahara heats both, so the safety stops watch both.
    public let cpuMax: Double?
    /// Mean of the die sensors, or `nil` if no die sensors are available.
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
    /// - Die: `PMU tdie*` (M2/M3/M4, whole-chip) and `pACC`/`eACC`/`GPU MTR Temp`
    ///   (M1 CPU clusters and GPU).
    /// - Battery: any name containing "battery" (e.g. `gas gauge battery`).
    public init(classifying raw: [SensorReading]) {
        let valid = raw.filter { Self.plausibleRange.contains($0.celsius) }
        let die = valid.filter { Self.isDieSensor($0.name) }.map(\.celsius)
        let battery = valid.filter { $0.name.lowercased().contains("battery") }.map(\.celsius)
        self.init(
            cpuMax: die.max(),
            cpuAverage: die.isEmpty ? nil : die.reduce(0, +) / Double(die.count),
            battery: battery.max(),
            readings: valid
        )
    }

    static func isDieSensor(_ name: String) -> Bool {
        let lower = name.lowercased()
        let cluster = lower.hasPrefix("pacc") || lower.hasPrefix("eacc") || lower.hasPrefix("gpu")
        return lower.hasPrefix("pmu tdie") || (cluster && lower.contains("mtr temp"))
    }
}
