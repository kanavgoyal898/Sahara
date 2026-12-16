/// What Sahara steers by. Chosen automatically (see `suited(to:)`); people
/// only ever see the case temperature.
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
    /// The interface's own threads still outrank the workers.
    public var defaultWorkerCount: Int {
        switch self {
        case .chassis: LoadGenerator.allCoresWorkerCount
        case .cpu: LoadGenerator.defaultWorkerCount
        }
    }

    /// How long before the "ready by" time a scheduled warm-up starts. A live
    /// run took the chassis from 21 to 31 °C in 25 minutes; the CPU is warm in a few.
    public var warmUpLead: Double {
        switch self {
        case .chassis: 30 * 60
        case .cpu: 5 * 60
        }
    }

    /// Default session length. Heat takes a while to soak into the case.
    public var defaultDuration: Double {
        switch self {
        case .chassis: 45 * 60
        case .cpu: 30 * 60
        }
    }

    /// The mode a session on this Mac would use, for describing schedules.
    /// Tries a few times, as a session does, so one missing battery reading
    /// doesn't look like a Mac without the sensor. Assumes there is one if the
    /// sensors can't be read at all.
    public static func detect(from source: any TemperatureSource, clock: any SessionClock = SystemClock()) -> HeatMode {
        var couldRead = false
        for attempt in 1...SafetyLimits().maxConsecutiveSensorFailures {
            if attempt > 1 { clock.sleep(HeatSession.startRetryInterval) }
            guard let snapshot = try? source.read() else { continue }
            if snapshot.battery != nil { return .chassis }
            couldRead = true
        }
        return couldRead ? .cpu : .chassis
    }

    /// Steer by the case (battery) temperature when there's a sensor for it,
    /// and by the CPU otherwise (for example on desktop Macs).
    public static func suited(to readings: Readings) -> HeatMode {
        readings.batteryCelsius == nil ? .cpu : .chassis
    }
}
