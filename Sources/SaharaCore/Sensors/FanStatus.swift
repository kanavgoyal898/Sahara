/// Speeds of one fan, in RPM.
public struct FanReading: Sendable, Equatable {
    public let actual: Double
    public let minimum: Double
    public let maximum: Double

    public init(actual: Double, minimum: Double, maximum: Double) {
        self.actual = actual
        self.minimum = minimum
        self.maximum = maximum
    }

    /// How hard the fan is working: 0 when off or at minimum, 1 at maximum.
    public var load: Double {
        guard maximum > minimum, actual > minimum else { return 0 }
        return min((actual - minimum) / (maximum - minimum), 1)
    }
}

/// All fans in the machine. Empty on fanless Macs.
public struct FanStatus: Sendable, Equatable {
    public let fans: [FanReading]

    public init(fans: [FanReading]) {
        self.fans = fans
    }

    /// The busiest fan's load, or `nil` if there are no fans.
    public var load: Double? { fans.map(\.load).max() }

    /// The fastest fan's speed, or `nil` if there are no fans.
    public var fastestRPM: Double? { fans.map(\.actual).max() }
}
