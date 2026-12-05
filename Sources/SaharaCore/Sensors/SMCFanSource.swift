import CSMC

/// Reads fan speeds from the System Management Controller. Works without root.
public struct SMCFanSource: FanSource {
    public init() {}

    public func read() -> FanStatus? {
        var buffer = [SaharaFan](repeating: SaharaFan(), count: 8)
        let count = Int(SaharaReadFans(&buffer, Int32(buffer.count)))
        guard count >= 0 else { return nil }
        return FanStatus(
            fans: buffer.prefix(count).map {
                FanReading(actual: $0.actual, minimum: $0.minimum, maximum: $0.maximum)
            })
    }
}
