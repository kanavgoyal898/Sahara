/// What Sahara steers by.
public enum HeatMode: String, CaseIterable, Sendable {
    /// Warm the whole case: steer by battery temperature, which sits under the
    /// palm rests, and hold back when the fans speed up so heat stays inside.
    case chassis
    /// Steer by CPU die temperature. Faster, but heat stays near the hinge.
    case cpu

    /// Allowed targets for this mode.
    public var targetRange: ClosedRange<Double> {
        switch self {
        case .chassis: SafetyLimits.chassisTargetFloor...SafetyLimits.chassisTargetCeiling
        case .cpu: SafetyLimits.targetFloor...SafetyLimits.targetCeiling
        }
    }

    /// The temperature this mode controls, from a set of readings.
    public func controlledCelsius(_ readings: Readings) -> Double? {
        switch self {
        case .chassis: readings.batteryCelsius
        case .cpu: readings.cpuCelsius
        }
    }

    /// Default session length. Heat takes a while to soak into the case.
    public var defaultDuration: Double {
        switch self {
        case .chassis: 45 * 60
        case .cpu: 30 * 60
        }
    }
}
