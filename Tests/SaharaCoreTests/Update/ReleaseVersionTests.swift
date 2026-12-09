import Testing

@testable import SaharaCore

@Suite("Release version")
struct ReleaseVersionTests {
    @Test func parsesPlainAndTaggedVersions() {
        #expect(ReleaseVersion("0.5.3") == ReleaseVersion(0, 5, 3))
        #expect(ReleaseVersion("v1.10.0") == ReleaseVersion(1, 10, 0))
        #expect(ReleaseVersion(" 0.5.2\n") == ReleaseVersion(0, 5, 2))
        #expect(ReleaseVersion("0.5.2")?.description == "0.5.2")
    }

    @Test(arguments: ["", "v", "1", "1.2", "1.2.3.4", "1..3", "1.2.x", "1.2.3-beta", "-1.2.3", "١.٢.٣", "latest"])
    func rejectsAnythingElse(text: String) {
        #expect(ReleaseVersion(text) == nil)
    }

    @Test func ordersNumericallyNotAlphabetically() {
        #expect(ReleaseVersion(0, 5, 2) < ReleaseVersion(0, 5, 3))
        #expect(ReleaseVersion(0, 9, 9) < ReleaseVersion(0, 10, 0))
        #expect(ReleaseVersion(0, 10, 0) < ReleaseVersion(1, 0, 0))
        #expect(!(ReleaseVersion(0, 5, 3) < ReleaseVersion(0, 5, 3)))
    }
}

@Suite("Installation")
struct InstallationTests {
    @Test func homebrewCellarPathsUseThatPrefixesBrew() {
        #expect(
            Installation.classify(resolvedPath: "/opt/homebrew/Cellar/sahara/0.5.2/bin/sahara")
                == .homebrew(brew: "/opt/homebrew/bin/brew"))
        #expect(
            Installation.classify(resolvedPath: "/usr/local/Cellar/sahara/0.5.2/bin/sahara")
                == .homebrew(brew: "/usr/local/bin/brew"))
    }

    @Test func swiftPMBuildsAreDevelopmentBuilds() {
        let path = "/Users/me/Sahara/.build/arm64-apple-macosx/release/sahara"
        #expect(Installation.classify(resolvedPath: path) == .development(binary: path))
    }

    @Test func anythingElseIsAStandaloneBinary() {
        for path in ["/usr/local/bin/sahara", "/Users/me/.local/bin/sahara", "/opt/tools/sahara"] {
            #expect(Installation.classify(resolvedPath: path) == .standalone(binary: path))
        }
    }
}

@Suite("GitHub releases")
struct GitHubReleasesTests {
    @Test func readsTheVersionFromTheLatestRedirect() throws {
        let url = "https://github.com/kanavgoyal898/Sahara/releases/tag/v0.5.3"
        #expect(try GitHubReleases.version(fromLatestURL: url) == ReleaseVersion(0, 5, 3))
    }

    @Test func noReleaseWhenLatestDoesNotRedirectToATag() {
        // With no releases, /latest stays on the releases page.
        #expect(throws: UpdateError.noRelease) {
            try GitHubReleases.version(fromLatestURL: "https://github.com/kanavgoyal898/Sahara/releases")
        }
    }

    @Test func baseURLComesFromTheEnvironmentLikeTheInstallScript() {
        #expect(GitHubReleases.standard(environment: [:]).baseURL == GitHubReleases.defaultBaseURL)
        #expect(GitHubReleases.standard(environment: ["SAHARA_BASE_URL": ""]).baseURL == GitHubReleases.defaultBaseURL)
        #expect(
            GitHubReleases.standard(environment: ["SAHARA_BASE_URL": "http://localhost:8000/r/"]).baseURL
                == "http://localhost:8000/r")
    }
}
