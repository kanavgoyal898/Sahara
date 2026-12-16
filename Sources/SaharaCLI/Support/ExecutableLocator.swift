import Foundation

/// Finds the path this `sahara` was launched from, for scheduled jobs to run.
///
/// Symlinks are kept, not resolved: Homebrew's `/opt/homebrew/bin/sahara`
/// survives upgrades, while the versioned Cellar path it points to doesn't.
enum ExecutableLocator {
    static func current() -> String? {
        resolve(
            argv0: CommandLine.arguments.first ?? "",
            workingDirectory: FileManager.default.currentDirectoryPath,
            searchPath: ProcessInfo.processInfo.environment["PATH"] ?? "",
            isExecutable: FileManager.default.isExecutableFile(atPath:)
        )
    }

    static func resolve(
        argv0: String, workingDirectory: String, searchPath: String, isExecutable: (String) -> Bool
    ) -> String? {
        guard !argv0.isEmpty else { return nil }
        if argv0.contains("/") {
            return absolute(argv0, workingDirectory: workingDirectory)
        }
        for directory in searchPath.split(separator: ":") where !directory.isEmpty {
            // PATH can hold relative entries such as `.`, which launchd couldn't find.
            let candidate = absolute(directory + "/" + argv0, workingDirectory: workingDirectory)
            if isExecutable(candidate) { return candidate }
        }
        return nil
    }

    private static func absolute(_ path: String, workingDirectory: String) -> String {
        URL(fileURLWithPath: path.hasPrefix("/") ? path : workingDirectory + "/" + path).standardized.path
    }

    /// True for binaries inside a SwiftPM build folder, which move or vanish on clean.
    static func isDevelopmentBuild(_ path: String) -> Bool {
        path.contains("/.build/")
    }
}
