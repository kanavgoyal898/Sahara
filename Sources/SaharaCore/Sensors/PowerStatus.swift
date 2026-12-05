public struct PowerStatus: Sendable, Equatable {
    /// `true` when running from the power adapter.
    public let isOnAC: Bool
    /// Battery charge percentage, or `nil` on machines without a battery.
    public let batteryPercent: Int?

    public init(isOnAC: Bool, batteryPercent: Int?) {
        self.isOnAC = isOnAC
        self.batteryPercent = batteryPercent
    }
}
