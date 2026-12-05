/// Everything the safety policy looks at on each tick.
public struct Readings: Sendable, Equatable {
    public var cpuCelsius: Double?
    public var batteryCelsius: Double?
    public var thermalLevel: ThermalLevel
    public var isLowPowerModeEnabled: Bool
    public var power: PowerStatus
    /// Consecutive ticks on which the temperature source threw.
    public var consecutiveSensorFailures: Int

    public init(
        cpuCelsius: Double?,
        batteryCelsius: Double?,
        thermalLevel: ThermalLevel,
        isLowPowerModeEnabled: Bool,
        power: PowerStatus,
        consecutiveSensorFailures: Int = 0
    ) {
        self.cpuCelsius = cpuCelsius
        self.batteryCelsius = batteryCelsius
        self.thermalLevel = thermalLevel
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.power = power
        self.consecutiveSensorFailures = consecutiveSensorFailures
    }
}
