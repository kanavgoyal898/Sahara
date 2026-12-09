import Foundation

/// Where releases are published.
public protocol ReleaseSource: Sendable {
    /// The newest published release.
    func latestVersion() throws(UpdateError) -> ReleaseVersion
    /// Downloads one asset of `version`'s release to `destination`.
    func download(_ asset: String, of version: ReleaseVersion, to destination: URL) throws(UpdateError)
}

/// GitHub releases, fetched with `/usr/bin/curl` the same way `scripts/install.sh` does.
public struct GitHubReleases: ReleaseSource {
    public static let defaultBaseURL = "https://github.com/kanavgoyal898/Sahara/releases"

    /// The releases page, e.g. `https://github.com/owner/repo/releases`.
    public let baseURL: String

    public init(baseURL: String = defaultBaseURL) {
        self.baseURL = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
    }

    /// Uses `SAHARA_BASE_URL` when set, like the install script, for mirrors and testing.
    public static func standard(environment: [String: String] = ProcessInfo.processInfo.environment)
        -> GitHubReleases
    {
        GitHubReleases(baseURL: environment["SAHARA_BASE_URL"].flatMap { $0.isEmpty ? nil : $0 } ?? defaultBaseURL)
    }

    public func latestVersion() throws(UpdateError) -> ReleaseVersion {
        // `/latest` redirects to `/tag/vX.Y.Z`; read the version from where it lands.
        let result = ProcessRunner.run(
            "/usr/bin/curl",
            ["-fsSLI", "--max-time", "30", "-o", "/dev/null", "-w", "%{url_effective}", "\(baseURL)/latest"])
        guard result.status == 0 else {
            // On failure curl prints its error, then the -w URL; keep just the error.
            throw .network(result.output.split(separator: "\n").first.map(String.init) ?? "curl failed")
        }
        return try Self.version(fromLatestURL: result.output)
    }

    public func download(_ asset: String, of version: ReleaseVersion, to destination: URL) throws(UpdateError) {
        let url = "\(baseURL)/download/v\(version)/\(asset)"
        let result = ProcessRunner.run(
            "/usr/bin/curl", ["-fsSL", "--max-time", "300", "-o", destination.path, url])
        guard result.status == 0 else {
            throw .network("download of \(url) failed" + (result.output.isEmpty ? "" : ": \(result.output)"))
        }
    }

    /// The version in a `.../releases/tag/vX.Y.Z` URL.
    static func version(fromLatestURL url: String) throws(UpdateError) -> ReleaseVersion {
        guard let tag = url.split(separator: "/").last, tag.hasPrefix("v"),
            let version = ReleaseVersion(String(tag))
        else { throw .noRelease }
        return version
    }
}
