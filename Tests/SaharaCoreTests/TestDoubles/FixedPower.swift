@testable import SaharaCore

struct FixedPower: PowerProvider {
    var value = PowerStatus(isOnAC: true, batteryPercent: 100)
    func status() -> PowerStatus { value }
}
