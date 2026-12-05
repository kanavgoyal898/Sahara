import os

/// Thread-safe, live controls for a running session: the target can be
/// changed, heating paused, and a stop requested from any thread.
///
/// Every target change goes through `SafetyLimits.clampTarget`, so
/// interactive input can never push the session outside the safe range.
public final class SessionControl: Sendable {
    private struct State {
        var targetCelsius: Double
        var isPaused = false
        var isStopRequested = false
    }

    private let state: OSAllocatedUnfairLock<State>

    public init(targetCelsius: Double) {
        state = OSAllocatedUnfairLock(
            initialState: State(targetCelsius: SafetyLimits.clampTarget(targetCelsius).target))
    }

    public var targetCelsius: Double { state.withLock { $0.targetCelsius } }
    public var isPaused: Bool { state.withLock { $0.isPaused } }
    public var isStopRequested: Bool { state.withLock { $0.isStopRequested } }

    /// Sets the target, clamped to the safe range. Returns the value applied.
    @discardableResult
    public func setTarget(_ celsius: Double) -> Double {
        let clamped = SafetyLimits.clampTarget(celsius).target
        state.withLock { $0.targetCelsius = clamped }
        return clamped
    }

    /// Nudges the target by `delta` degrees, clamped to the safe range. Returns the value applied.
    @discardableResult
    public func adjustTarget(by delta: Double) -> Double {
        state.withLock { s in
            s.targetCelsius = SafetyLimits.clampTarget(s.targetCelsius + delta).target
            return s.targetCelsius
        }
    }

    /// Toggles pause. Returns `true` if the session is now paused.
    @discardableResult
    public func togglePause() -> Bool {
        state.withLock { s in
            s.isPaused.toggle()
            return s.isPaused
        }
    }

    public func requestStop() {
        state.withLock { $0.isStopRequested = true }
    }
}
