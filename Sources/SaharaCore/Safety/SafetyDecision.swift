public enum SafetyDecision: Sendable, Equatable {
    /// Heating may continue with duty no higher than `maxDuty`.
    case proceed(maxDuty: Double, warning: String?)
    /// Heating must stop now.
    case abort(AbortReason)
}
