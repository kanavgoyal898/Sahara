import Testing

@testable import SaharaCLI

@Suite("Start command arguments")
struct StartCommandTests {
    @Test(arguments: [
        ["--mode", "cpu"], ["--mode", "gpu"], ["--mode=chassis"], ["-m", "cpu"], ["--no-gpu"], ["--no-cpu"],
        ["--cores", "4"], ["-c", "4"], ["--quiet"],
    ])
    func thereIsNoChoiceOfHowToHeat(arguments: [String]) {
        #expect(throws: (any Error).self) { _ = try StartCommand.parse(arguments) }
    }

    @Test(arguments: [[], ["--preset", "warm"], ["-t", "35", "-d", "1h"], ["--gentle"]])
    func acceptsTheWarmthOptions(arguments: [String]) {
        #expect(throws: Never.self) { _ = try StartCommand.parse(arguments) }
    }

    @Test func helpDoesNotMentionModes() {
        let help = StartCommand.helpMessage().lowercased()
        #expect(!help.contains("--mode"))
        #expect(!help.contains("chassis"))
    }
}
