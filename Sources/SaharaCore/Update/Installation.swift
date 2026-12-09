/// How this copy of `sahara` was installed, which decides how it gets updated.
public enum Installation: Equatable, Sendable {
    /// Installed by Homebrew; update by running this `brew`.
    case homebrew(brew: String)
    /// A plain binary from the install script or `make install`; update by replacing it.
    case standalone(binary: String)
    /// A SwiftPM build in a checkout; update with `git pull` and a rebuild.
    case development(binary: String)

    /// Classifies the binary at `path`, which should have its symlinks resolved, so that
    /// Homebrew's `bin/sahara` link shows up as its `Cellar/sahara/<version>/bin/sahara` target.
    public static func classify(resolvedPath path: String) -> Installation {
        if path.contains("/.build/") { return .development(binary: path) }
        if let range = path.range(of: "/Cellar/sahara/") {
            let prefix = path[..<range.lowerBound]
            return .homebrew(brew: (prefix.isEmpty ? "" : String(prefix)) + "/bin/brew")
        }
        return .standalone(binary: path)
    }
}
