/// Drives several loads (such as CPU and GPU) with the same duty cycle.
public final class CompositeLoad: LoadSink, @unchecked Sendable {
    public let parts: [any LoadSink]

    public init(_ parts: [any LoadSink]) {
        self.parts = parts
    }

    public func start() { parts.forEach { $0.start() } }

    public func setDuty(_ duty: Double) { parts.forEach { $0.setDuty(duty) } }

    public func stop() { parts.forEach { $0.stop() } }
}
