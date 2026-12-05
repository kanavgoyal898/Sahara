public enum SessionOutcome: Sendable, Equatable {
    case completed
    case interrupted
    case aborted(AbortReason)
}
