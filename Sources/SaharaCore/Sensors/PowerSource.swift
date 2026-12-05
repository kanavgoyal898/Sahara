import Foundation
import IOKit.ps

public struct PowerStatus: Sendable, Equatable {
    /// `true` when running from the power adapter.
    public let isOnAC: Bool
    /// Battery charge percentage, or `nil` on machines without a battery.
    public let batteryPercent: Int?

    public init(isOnAC: Bool, batteryPercent: Int?) {
        self.isOnAC = isOnAC
        self.batteryPercent = batteryPercent
    }
}

public protocol PowerProvider: Sendable {
    func status() -> PowerStatus
}

/// Reads power state via the public IOPowerSources API.
public struct IOKitPowerProvider: PowerProvider {
    public init() {}

    public func status() -> PowerStatus {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            // Unknown: report "on battery, unknown charge" so the safety policy stays conservative.
            return PowerStatus(isOnAC: false, batteryPercent: nil)
        }
        let providing = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?
        let isOnAC = providing == kIOPMACPowerKey

        var percent: Int?
        let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] ?? []
        for source in sources {
            guard
                let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue()
                    as? [String: Any],
                description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let current = description[kIOPSCurrentCapacityKey] as? Int,
                let max = description[kIOPSMaxCapacityKey] as? Int, max > 0
            else { continue }
            percent = Int((Double(current) / Double(max) * 100).rounded())
        }
        return PowerStatus(isOnAC: isOnAC, batteryPercent: percent)
    }
}
