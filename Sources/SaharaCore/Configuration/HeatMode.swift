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

    /// Default number of worker threads, read from this Mac at run time.
    ///
    /// Chassis mode uses every core: a live run with two cores free held the CPU
    /// near 70 °C at full effort, too little heat to warm the case quickly.
    /// Workers still run at utility QoS, so apps keep priority.
    public var defaultWorkerCount: Int {
        switch self {
        case .chassis: LoadGenerator.allCoresWorkerCount
        case .cpu: LoadGenerator.defaultWorkerCount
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
