/// Slow outer loop for chassis mode: turns "how far is the chassis from its
/// target" into an aim for the CPU temperature, which `HeatController` then
/// tracks.
///
/// - While the chassis is below target, the CPU aim rises; once it's above,
///   the aim falls (faster than it rose, since overshoot is the thing to avoid).
/// - When the fans pass `fanLoadThreshold`, heat is being blown out of the
///   vents rather than into the case, so the aim stops rising. Easing off for
///   the fans is `FanGovernor`'s job, through an effort cap: moving the aim
///   for them made effort swing between 0% and 100%.
/// - The aim always stays within `aimRange`, by default 55 °C to 3 °C below the
///   CPU target ceiling, leaving room for overshoot before the emergency stop.
/// - The lowest aim is still warmer than an idle CPU, so the aim alone can't
///   stop heating a case that is already too warm: `effortCap` does that.
/// - Without a chassis reading the aim holds steady; the safety policy still
///   applies to every tick, and stops the session if the reading stays away.
public struct ChassisController: Sendable {
    /// The aim stops rising once the fans pass this share of their range.
    public static let defaultFanLoadThreshold = FanGovernor.defaultTargetLoad

    /// Degrees above the chassis target at which heating is cut entirely.
    public static let overshootMargin: Double = 1

    /// CPU aim change per second, per °C of chassis error (while below target).
    public var riseRate: Double
    /// Multiplier on `riseRate` when the chassis is above target.
    public var fallMultiplier: Double
    /// Fan load above which heat is mostly leaving through the vents.
    public var fanLoadThreshold: Double
    public var aimRange: ClosedRange<Double>

    public private(set) var aimCelsius: Double

    public init(
        initialAim: Double = 75,
        riseRate: Double = 0.15,
        fallMultiplier: Double = 3,
        fanLoadThreshold: Double = ChassisController.defaultFanLoadThreshold,
        aimRange: ClosedRange<Double> = 55...(SafetyLimits.targetCeiling - 3)
    ) {
        self.riseRate = riseRate
        self.fallMultiplier = fallMultiplier
        self.fanLoadThreshold = fanLoadThreshold
        self.aimRange = aimRange
        self.aimCelsius = min(max(initialAim, aimRange.lowerBound), aimRange.upperBound)
    }

    /// `true` if the fans are working hard enough that the aim backs off.
    public func fansAreLimiting(_ fanLoad: Double?) -> Bool {
        (fanLoad ?? 0) > fanLoadThreshold
    }

    /// The most effort allowed for a chassis temperature: 1 up to the target,
    /// falling evenly to 0 at `overshootMargin` above it. A taper rather than a
    /// cut-off, so effort doesn't swing around the target.
    public static func effortCap(target: Double, chassis: Double?) -> Double {
        guard let chassis else { return 1 }
        return min(max(1 - (chassis - target) / overshootMargin, 0), 1)
    }

    /// Updates and returns the CPU aim.
    public mutating func update(target: Double, chassis: Double?, fanLoad: Double?, dt: Double) -> Double {
        let dt = max(dt, 0)
        guard let chassis else { return aimCelsius }
        let error = target - chassis
        if error < 0 {
            aimCelsius += riseRate * fallMultiplier * error * dt
        } else if !fansAreLimiting(fanLoad) {
            aimCelsius += riseRate * error * dt
        }
        aimCelsius = min(max(aimCelsius, aimRange.lowerBound), aimRange.upperBound)
        return aimCelsius
    }
}
