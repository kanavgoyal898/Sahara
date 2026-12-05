import CIOHID
import Foundation

/// Reads Apple Silicon temperature sensors through the IOHID event system.
/// Works without root. On Intel Macs no die sensors are reported, so
/// `cpuMax` is `nil` and callers fall back to the system thermal state.
public struct HIDTemperatureSource: TemperatureSource {
    public init() {}

    public func read() throws(SensorError) -> TemperatureSnapshot {
        guard
            let array = SaharaCopyTemperatureReadings(),
            let entries = array as? [[String: Any]]
        else {
            throw .unavailable
        }
        let nameKey = SaharaSensorNameKey as String
        let celsiusKey = SaharaSensorCelsiusKey as String
        let raw = entries.compactMap { entry -> SensorReading? in
            guard
                let name = entry[nameKey] as? String,
                let celsius = entry[celsiusKey] as? Double
            else { return nil }
            return SensorReading(name: name, celsius: celsius)
        }
        return TemperatureSnapshot(classifying: raw)
    }
}
