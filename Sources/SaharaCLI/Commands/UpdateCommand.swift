import ArgumentParser
import Foundation
import SaharaCore

struct UpdateCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "update",
        abstract: "Update Sahara to the latest release.",
        discussion: """
            A Homebrew install is updated with 'brew upgrade sahara'. A copy from the
            install script or 'make install' is replaced in place, after the download
            is checked against its published SHA-256 checksum, so schedules keep working.
            A session that's already running carries on with the old version.
            """
    )

    @Flag(help: "Only check whether a newer release is out.")
    var check = false

    func run() throws {
        let terminal = Terminal()
        guard let current = ReleaseVersion(Sahara.configuration.version) else {
            terminal.error("This build has no release version, so it can't be updated.")
            throw ExitCode(1)
        }
        guard let launched = ExecutableLocator.current() else {
            terminal.error("Couldn't work out where sahara is installed. Run it by its full path.")
            throw ExitCode(1)
        }
        let path = URL(fileURLWithPath: launched).resolvingSymlinksInPath().path
        let installation = Installation.classify(resolvedPath: path)

        let source = GitHubReleases.standard()
        let latest: ReleaseVersion
        do {
            latest = try source.latestVersion()
        } catch {
            terminal.error(error.description)
            throw ExitCode(1)
        }

        guard latest > current else {
            terminal.line("Sahara \(current) is up to date.")
            return
        }
        terminal.line("Sahara \(latest) is available (you have \(current)).")
        if check {
            terminal.line("Run 'sahara update' to install it.")
            return
        }

        switch installation {
        case .development(let binary):
            terminal.error(
                "\(binary) is a development build. Update the checkout with 'git pull && make install' instead.")
            throw ExitCode(1)

        case .homebrew(let brew):
            guard FileManager.default.isExecutableFile(atPath: brew) else {
                terminal.error("Sahara came from Homebrew, but \(brew) is missing. Run 'brew upgrade sahara'.")
                throw ExitCode(1)
            }
            terminal.line("Updating with Homebrew...")
            let status = Self.runInheritingOutput(brew, ["upgrade", "sahara"])
            guard status == 0 else {
                terminal.error("'brew upgrade sahara' failed (exit status \(status)).")
                throw ExitCode(1)
            }

        case .standalone(let binary):
            terminal.line("Downloading and verifying Sahara \(latest)...")
            do {
                try BinaryUpdater(source: source).install(latest, over: URL(fileURLWithPath: binary))
            } catch {
                terminal.error(error.description)
                throw ExitCode(1)
            }
            terminal.line("Updated \(binary) to \(latest).")
        }
    }

    /// Runs a command with this terminal's input and output, returning its exit status.
    private static func runInheritingOutput(_ executable: String, _ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        do {
            try process.run()
        } catch {
            return -1
        }
        process.waitUntilExit()
        return process.terminationStatus
    }
}
