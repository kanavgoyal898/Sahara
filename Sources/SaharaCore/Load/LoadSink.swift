/// Something that turns a duty cycle into heat.
public protocol LoadSink: AnyObject, Sendable {
    func start()
    /// Sets the duty cycle (`0...1`) and refreshes the watchdog heartbeat.
    func setDuty(_ duty: Double)
    /// Stops all work and waits for workers to exit.
    func stop()
    /// `false` before `start()`, after `stop()`, or once a watchdog or an error
    /// has ended the work.
    var isRunning: Bool { get }
    /// `true` once an error has ended the work for good; starting again does nothing.
    var hasFailed: Bool { get }
}

extension LoadSink {
    public var hasFailed: Bool { false }
}
