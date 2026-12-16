/// Everything the safety policy looks at on each tick.
public struct Readings: Sendable, Equatable {
    public var cpuCelsius: Double?
    public var batteryCelsius: Double?
    public var thermalLevel: ThermalLevel
    public var isLowPowerModeEnabled: Bool
    public var power: PowerStatus
    /// Consecutive ticks on which the temperature source threw or, in chassis
    /// mode, had no battery reading.
    public var consecutiveSensorFailures: Int
    /// Fan speeds, or `nil` if unknown. Informational: not a safety signal.
    public var fans: FanStatus?

    public init(
        cpuCelsius: Double?,
        batteryCelsius: Double?,
        thermalLevel: ThermalLevel,
        isLowPowerModeEnabled: Bool,
        power: PowerStatus,
        consecutiveSensorFailures: Int = 0,
        fans: FanStatus? = nil
    ) {
        self.cpuCelsius = cpuCelsius
        self.batteryCelsius = batteryCelsius
        self.thermalLevel = thermalLevel
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.power = power
        self.consecutiveSensorFailures = consecutiveSensorFailures
        self.fans = fans
    }
}
