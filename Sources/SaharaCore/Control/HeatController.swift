/// Proportional–integral controller that turns "how far below target are we"
/// into a CPU duty cycle in `0...1`.
///
/// Safety properties:
/// - Output is always clamped to `0...maxDuty`.
/// - Ramp-up is slew-limited; ramp-down is immediate (cooling is always safe).
/// - Above target the output falls smoothly; at `overshootMargin` °C above
///   target it is forced to zero regardless of the integral.
/// - The integral is clamped to `0...integralLimit` with conditional-integration anti-windup.
public struct HeatController: Sendable {
    public var proportionalGain: Double
    public var integralGain: Double
    /// Maximum duty increase per second.
    public var maxRampPerSecond: Double
    public var integralLimit: Double
    /// Degrees above target at which heating is cut entirely.
    public var overshootMargin: Double

    public private(set) var duty: Double = 0
    private var integral: Double = 0

    public init(
        proportionalGain: Double = 0.08,
        integralGain: Double = 0.01,
        maxRampPerSecond: Double = 0.1,
        integralLimit: Double = 100,
        overshootMargin: Double = 3
    ) {
        self.proportionalGain = proportionalGain
        self.integralGain = integralGain
        self.maxRampPerSecond = maxRampPerSecond
        self.integralLimit = integralLimit
        self.overshootMargin = overshootMargin
    }

    /// Computes the next duty cycle.
    /// - Parameters:
    ///   - target: Desired CPU temperature (°C).
    ///   - current: Measured CPU temperature (°C), or `nil` if unknown.
    ///   - dt: Seconds since the previous update.
    ///   - maxDuty: Upper bound imposed by the safety policy.
    public mutating func update(target: Double, current: Double?, dt: Double, maxDuty: Double) -> Double {
        let cap = min(max(maxDuty, 0), 1)
        let dt = max(dt, 0)
        let desired: Double

        if let current {
            let error = target - current
            if error <= -overshootMargin {
                // Well above target: stop heating outright and bleed off the integral.
                integral = clampIntegral(integral + error * dt)
                desired = 0
            } else {
                let output = proportionalGain * error + integralGain * integral
                // Anti-windup: don't integrate further into a saturated output.
                let saturatedHigh = output >= cap && error > 0
                let saturatedLow = output <= 0 && error < 0
                if !saturatedHigh && !saturatedLow {
                    integral = clampIntegral(integral + error * dt)
                }
                desired = proportionalGain * error + integralGain * integral
            }
        } else {
            // No temperature: run at whatever the safety policy permits.
            desired = cap
        }

        let bounded = min(max(desired, 0), cap)
        let ceiling = duty + maxRampPerSecond * dt
        duty = min(bounded, ceiling)
        return duty
    }

    private func clampIntegral(_ value: Double) -> Double {
        min(max(value, 0), integralLimit)
    }

    public mutating func reset() {
        duty = 0
        integral = 0
    }
}
