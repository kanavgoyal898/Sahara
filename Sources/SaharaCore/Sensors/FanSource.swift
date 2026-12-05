/// Anything that can report fan speeds.
public protocol FanSource: Sendable {
    /// Current fan speeds, or `nil` if they can't be read.
    func read() -> FanStatus?
}

/// A fan source for machines or tests without fan information.
public struct NoFanSource: FanSource {
    public init() {}
    public func read() -> FanStatus? { nil }
}
