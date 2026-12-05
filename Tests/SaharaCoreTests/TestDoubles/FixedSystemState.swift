@testable import SaharaCore

struct FixedSystemState: SystemStateProvider {
    var thermalLevel: ThermalLevel = .nominal
    var isLowPowerModeEnabled = false
}
