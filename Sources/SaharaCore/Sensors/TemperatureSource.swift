/// Anything that can report the machine's temperatures.
public protocol TemperatureSource: Sendable {
    func read() throws(SensorError) -> TemperatureSnapshot
}
