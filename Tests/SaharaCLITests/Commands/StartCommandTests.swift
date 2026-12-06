import Testing

@testable import SaharaCLI

@Suite("Start command arguments")
struct StartCommandTests {
    @Test(arguments: [
        ["--mode", "chassis"], ["--mode", "cpu"], ["--mode", "anything"], ["--mode=cpu"], ["-m", "cpu"],
    ])
    func acceptsTheRetiredModeOptionWithAnyValue(arguments: [String]) throws {
        let command = try StartCommand.parse(arguments)
        #expect(command.mode != nil)
    }

    @Test func modeStillNeedsAValue() {
        #expect(throws: (any Error).self) { _ = try StartCommand.parse(["--mode"]) }
    }

    @Test func modeIsHiddenFromHelp() {
        let help = StartCommand.helpMessage()
        #expect(!help.contains("--mode"))
        #expect(help.contains("--preset"))
    }

    @Test func unknownOptionsAreStillRejected() {
        #expect(throws: (any Error).self) { _ = try StartCommand.parse(["-z", "cpu"]) }
    }
}
