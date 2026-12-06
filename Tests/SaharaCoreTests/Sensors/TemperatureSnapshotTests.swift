import Testing

@testable import SaharaCore

@Suite("Temperature snapshot classification")
struct TemperatureSnapshotTests {
    @Test func classifiesAppleSiliconDieAndBatterySensors() {
        let snapshot = TemperatureSnapshot(classifying: [
            SensorReading(name: "PMU tdie1", celsius: 60),
            SensorReading(name: "PMU tdie2", celsius: 70),
            SensorReading(name: "PMU tdev1", celsius: 99),  // not a die sensor
            SensorReading(name: "gas gauge battery", celsius: 30),
            SensorReading(name: "gas gauge battery", celsius: 31),
            SensorReading(name: "NAND CH0 temp", celsius: 40),
        ])
        #expect(snapshot.cpuMax == 70)
        #expect(snapshot.cpuAverage == 65)
        #expect(snapshot.battery == 31)
        #expect(snapshot.readings.count == 6)
    }

    @Test func recognisesM1StyleClusterSensors() {
        #expect(TemperatureSnapshot.isDieSensor("pACC MTR Temp Sensor0"))
        #expect(TemperatureSnapshot.isDieSensor("eACC MTR Temp Sensor1"))
        // Sahara heats the GPU too, so its sensors count toward the emergency stop.
        #expect(TemperatureSnapshot.isDieSensor("GPU MTR Temp Sensor1"))
        #expect(!TemperatureSnapshot.isDieSensor("PMU tcal"))
    }

    @Test func discardsImplausibleReadings() {
        let snapshot = TemperatureSnapshot(classifying: [
            SensorReading(name: "PMU tdie1", celsius: -40),
            SensorReading(name: "PMU tdie2", celsius: 0),
            SensorReading(name: "PMU tdie3", celsius: 3000),
            SensorReading(name: "PMU tdie4", celsius: 55),
        ])
        #expect(snapshot.cpuMax == 55)
        #expect(snapshot.readings.count == 1)
    }

    @Test func reportsNilWhenNoDieSensorsExist() {
        let snapshot = TemperatureSnapshot(classifying: [SensorReading(name: "NAND CH0 temp", celsius: 40)])
        #expect(snapshot.cpuMax == nil)
        #expect(snapshot.cpuAverage == nil)
        #expect(snapshot.battery == nil)
    }
}
