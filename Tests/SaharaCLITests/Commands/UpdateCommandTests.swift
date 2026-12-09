import Testing

@testable import SaharaCLI
@testable import SaharaCore

@Suite("Update command")
struct UpdateCommandTests {
    @Test func parsesWithAndWithoutCheck() throws {
        #expect(try UpdateCommand.parse([]).check == false)
        #expect(try UpdateCommand.parse(["--check"]).check == true)
        #expect(throws: (any Error).self) { _ = try UpdateCommand.parse(["0.5.3"]) }
    }

    @Test func isASubcommandOfSahara() throws {
        #expect(try Sahara.parseAsRoot(["update", "--check"]) is UpdateCommand)
    }

    @Test func theAppVersionIsAReleaseVersion() {
        #expect(ReleaseVersion(Sahara.configuration.version) != nil)
    }
}
