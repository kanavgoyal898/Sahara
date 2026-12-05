/// Something that turns a duty cycle into heat.
public protocol LoadSink: AnyObject, Sendable {
    func start()
    /// Sets the duty cycle (`0...1`) and refreshes the watchdog heartbeat.
    func setDuty(_ duty: Double)
    /// Stops all work and waits for workers to exit.
    func stop()
}
