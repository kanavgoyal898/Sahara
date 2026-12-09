/// Slow loop for chassis mode that caps effort to hold the fans near a target
/// load, so heat goes into the case rather than out of the vents.
///
/// The fans lag the heat by up to two minutes (on an M3 Pro they took about
/// 20 s to start reacting and about 2 min to settle). Moving the CPU aim when
/// they crossed 45% made effort swing between 0% and 100% every 1.5–2.5 min.
/// This is a gentle proportional–integral loop on fan load instead: it lowers
/// the cap a little when the fans pass the target and lets it back up as they
/// settle, and it never cuts effort below `minimumCap`.
///
/// Without a fan reading (fanless Macs, or the SMC unavailable) the cap holds.
public struct FanGovernor: Sendable {
    /// Fan load to hold. In matched 15-minute runs from a 22.5 °C case on an
    /// M3 Pro, easing off at 45% warmed the case to 31.9 °C against 29.7 °C at 90%.
    public static let defaultTargetLoad = 0.45

    public var targetLoad: Double
    /// Cap change per unit of fan-load error.
    public var proportionalGain: Double
    /// Cap change per second, per unit of fan-load error.
    public var integralGain: Double
    /// Lowest cap: the fans alone never stop heating outright.
    public var minimumCap: Double

    private var integral: Double
    public private(set) var cap: Double = 1

    public init(
        targetLoad: Double = FanGovernor.defaultTargetLoad,
        proportionalGain: Double = 0.6,
        integralGain: Double = 0.008,
        minimumCap: Double = 0.25
    ) {
        self.targetLoad = targetLoad
        self.proportionalGain = proportionalGain
        self.integralGain = integralGain
        self.minimumCap = min(max(minimumCap, 0), 1)
        self.integral = 1
    }

    /// `true` while the cap is holding effort back.
    public var isLimiting: Bool { cap < 0.99 }

    /// Updates and returns the effort cap, in `minimumCap...1`.
    public mutating func update(fanLoad: Double?, dt: Double) -> Double {
        guard let fanLoad else { return cap }
        let error = targetLoad - fanLoad
        let proportional = proportionalGain * error
        // Anti-windup: the integral stays in the cap's own range.
        integral = clamp(integral + integralGain * error * max(dt, 0))
        cap = clamp(integral + proportional)
        return cap
    }

    private func clamp(_ value: Double) -> Double {
        min(max(value, minimumCap), 1)
    }
}
