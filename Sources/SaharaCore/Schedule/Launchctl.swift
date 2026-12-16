import Foundation

/// Manages jobs in the logged-in user's launchd domain with `/bin/launchctl`.
/// Needs no admin rights.
public struct Launchctl: ServiceManager {
    /// Longest to wait for a running job to exit, in seconds.
    static let unloadTimeout: TimeInterval = 10

    public init() {}

    private var domain: String { "gui/\(getuid())" }

    public func load(plistAt url: URL) throws(ScheduleError) {
        let (status, output) = run(["bootstrap", domain, url.path])
        guard status == 0 else {
            throw .launchctlFailed(output.isEmpty ? "exit status \(status)" : output)
        }
    }

    public func unload(label: String) {
        _ = run(["bootout", "\(domain)/\(label)"])
        // A running job takes a moment to wind down, and launchd refuses to load
        // the label again until it has.
        let deadline = Date().addingTimeInterval(Self.unloadTimeout)
        while run(["print", "\(domain)/\(label)"]).status == 0 && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    private func run(_ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return (process.terminationStatus, output)
    }
}
