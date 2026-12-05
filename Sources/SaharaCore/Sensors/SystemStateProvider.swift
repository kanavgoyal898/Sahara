/// OS-level signals that are independent of the raw sensors.
public protocol SystemStateProvider: Sendable {
    var thermalLevel: ThermalLevel { get }
    var isLowPowerModeEnabled: Bool { get }
}
