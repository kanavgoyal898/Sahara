import Testing

@testable import SaharaCLI

@Suite("Executable locator")
struct ExecutableLocatorTests {
    func resolve(_ argv0: String, cwd: String = "/Users/me", path: String = "/usr/bin:/opt/homebrew/bin") -> String? {
        ExecutableLocator.resolve(
            argv0: argv0, workingDirectory: cwd, searchPath: path,
            isExecutable: { $0 == "/opt/homebrew/bin/sahara" })
    }

    @Test func keepsAbsolutePathsWithoutResolvingSymlinks() {
        #expect(resolve("/opt/homebrew/bin/sahara") == "/opt/homebrew/bin/sahara")
    }

    @Test func makesRelativePathsAbsolute() {
        #expect(resolve("./bin/../bin/sahara", cwd: "/Users/me/tools") == "/Users/me/tools/bin/sahara")
    }

    @Test func searchesPathForABareName() {
        #expect(resolve("sahara") == "/opt/homebrew/bin/sahara")
        #expect(resolve("sahara", path: "/usr/bin") == nil)
        #expect(resolve("") == nil)
    }

    @Test func spotsDevelopmentBuilds() {
        #expect(ExecutableLocator.isDevelopmentBuild("/Users/me/Sahara/.build/release/sahara"))
        #expect(!ExecutableLocator.isDevelopmentBuild("/opt/homebrew/bin/sahara"))
    }

    @Test(arguments: [(".", "/Users/me/tools/sahara"), ("bin", "/Users/me/tools/bin/sahara")])
    func makesRelativePathEntriesAbsolute(entry: String, expected: String) {
        let found = ExecutableLocator.resolve(
            argv0: "sahara", workingDirectory: "/Users/me/tools", searchPath: "/usr/bin:" + entry,
            isExecutable: { !$0.hasPrefix("/usr/bin") })
        #expect(found == expected)
    }
}
