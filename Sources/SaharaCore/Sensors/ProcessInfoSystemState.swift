import Foundation

public struct ProcessInfoSystemState: SystemStateProvider {
    public init() {}

    public var thermalLevel: ThermalLevel { ThermalLevel(ProcessInfo.processInfo.thermalState) }
    public var isLowPowerModeEnabled: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled }
}
