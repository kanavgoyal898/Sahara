/// Slow outer loop for chassis mode: turns "how far is the chassis from its
/// target" into an aim for the CPU temperature, which `HeatController` then
/// tracks.
///
/// - While the chassis is below target, the CPU aim rises; once it's above,
///   the aim falls (faster than it rose, since overshoot is the thing to avoid).
/// - When the fans spin well above their minimum, heat is being blown out of
///   the vents rather than into the case, so the aim backs off instead of rising.
/// - The aim always stays within `aimRange`, by default 55 °C to 3 °C below the
///   CPU target ceiling, leaving room for overshoot before the emergency stop.
/// - Without a chassis reading the aim holds steady; the safety policy still
///   applies to every tick.
public struct ChassisController: Sendable {
    /// Fans may reach 90% of their range before the aim backs off: warmest
    /// fastest, at the cost of fan noise. A live run at 45% spent much of its
    /// time eased off with the fans around 4900 rpm.
    public static let defaultFanLoadThreshold = 0.9
    /// Backs off once the fans pass 45% of their range, for quieter sessions.
    public static let quietFanLoadThreshold = 0.45

    /// CPU aim change per second, per °C of chassis error (while below target).
    public var riseRate: Double
    /// Multiplier on `riseRate` when the chassis is above target.
    public var fallMultiplier: Double
    /// Fan load above which heat is mostly leaving through the vents.
    public var fanLoadThreshold: Double
    /// CPU aim reduction per second while the fans are above the threshold.
    public var fanBackoffRate: Double
    public var aimRange: ClosedRange<Double>

    public private(set) var aimCelsius: Double

    public init(
        initialAim: Double = 75,
        riseRate: Double = 0.15,
        fallMultiplier: Double = 3,
        fanLoadThreshold: Double = ChassisController.defaultFanLoadThreshold,
        fanBackoffRate: Double = 0.5,
        aimRange: ClosedRange<Double> = 55...(SafetyLimits.targetCeiling - 3)
    ) {
        self.riseRate = riseRate
        self.fallMultiplier = fallMultiplier
        self.fanLoadThreshold = fanLoadThreshold
        self.fanBackoffRate = fanBackoffRate
        self.aimRange = aimRange
        self.aimCelsius = min(max(initialAim, aimRange.lowerBound), aimRange.upperBound)
    }

    /// `true` if the fans are working hard enough that the aim backs off.
    public func fansAreLimiting(_ fanLoad: Double?) -> Bool {
        (fanLoad ?? 0) > fanLoadThreshold
    }

    /// Updates and returns the CPU aim.
    public mutating func update(target: Double, chassis: Double?, fanLoad: Double?, dt: Double) -> Double {
        let dt = max(dt, 0)
        if let chassis {
            let error = target - chassis
            if fansAreLimiting(fanLoad) {
                aimCelsius -= fanBackoffRate * dt
                if error < 0 { aimCelsius += riseRate * fallMultiplier * error * dt }
            } else {
                aimCelsius += riseRate * (error < 0 ? fallMultiplier : 1) * error * dt
            }
        } else if fansAreLimiting(fanLoad) {
            aimCelsius -= fanBackoffRate * dt
        }
        aimCelsius = min(max(aimCelsius, aimRange.lowerBound), aimRange.upperBound)
        return aimCelsius
    }
}
