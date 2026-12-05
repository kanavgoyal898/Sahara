import Testing
@testable import SaharaCore

@Suite("Duration parsing")
struct SessionDurationTests {
    @Test(arguments: [
        ("45s", 45.0), ("20m", 1200.0), ("1h", 3600.0), ("1h30m", 5400.0),
        ("15", 900.0), (" 2H ", 7200.0), ("1.5m", 90.0),
    ])
    func parsesValidDurations(text: String, seconds: Double) throws {
        #expect(try SessionDuration.parse(text) == seconds)
    }

    @Test(arguments: ["", "abc", "10x", "m", "5m3", "1h-2m"])
    func rejectsGarbage(text: String) {
        #expect(throws: SessionDuration.ParseError.invalid(text)) { try SessionDuration.parse(text) }
    }

    @Test(arguments: ["5s", "3h", "0"])
    func rejectsOutOfRange(text: String) {
        #expect(throws: SessionDuration.ParseError.outOfRange(text)) { try SessionDuration.parse(text) }
    }

    @Test func presetsStayBelowTargetCeiling() {
        for preset in Preset.allCases {
            #expect(preset.targetCelsius <= SafetyLimits.targetCeiling)
        }
    }
}
