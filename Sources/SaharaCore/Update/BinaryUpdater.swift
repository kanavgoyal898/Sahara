import CryptoKit
import Foundation

/// Replaces a standalone `sahara` binary with a published release.
///
/// Nothing touches the installed binary until the new one has been checked: the
/// archive must match its published SHA-256, contain a `sahara` binary, and that
/// binary must report the expected version. The new binary is then written next to
/// the old one and moved over it with a single `rename`, so the path always holds
/// either the old binary or the new one, never a partial file. A running session
/// keeps the old binary open and is unaffected.
public struct BinaryUpdater: Sendable {
    public let source: any ReleaseSource

    public init(source: any ReleaseSource) {
        self.source = source
    }

    public static func archiveName(for version: ReleaseVersion) -> String {
        "sahara-\(version)-macos-universal.tar.gz"
    }

    /// Installs `version` over the binary at `binary`.
    public func install(_ version: ReleaseVersion, over binary: URL) throws(UpdateError) {
        let directory = binary.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: directory.path) else {
            throw .notWritable(directory.path)
        }

        let work = FileManager.default.temporaryDirectory.appendingPathComponent("sahara-update-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: work) }
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        } catch {
            throw .fileSystem(error.localizedDescription)
        }

        let archive = Self.archiveName(for: version)
        let archiveURL = work.appendingPathComponent(archive)
        let checksumURL = work.appendingPathComponent(archive + ".sha256")
        try source.download(archive, of: version, to: archiveURL)
        try source.download(archive + ".sha256", of: version, to: checksumURL)
        try Self.verifyChecksum(of: archiveURL, against: checksumURL)

        let extracted = work.appendingPathComponent("extracted")
        let candidate = try Self.extractBinary(from: archiveURL, into: extracted)
        try Self.checkVersion(of: candidate, is: version)
        try Self.replace(binary, with: candidate)
    }

    static func verifyChecksum(of file: URL, against checksumFile: URL) throws(UpdateError) {
        let expected: String
        let data: Data
        do {
            expected =
                try String(contentsOf: checksumFile, encoding: .utf8)
                .split(whereSeparator: \.isWhitespace).first.map { $0.lowercased() } ?? ""
            data = try Data(contentsOf: file)
        } catch {
            throw .fileSystem(error.localizedDescription)
        }
        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard expected.count == 64, expected == actual else { throw .checksumMismatch }
    }

    static func extractBinary(from archive: URL, into directory: URL) throws(UpdateError) -> URL {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw .fileSystem(error.localizedDescription)
        }
        let result = ProcessRunner.run("/usr/bin/tar", ["-xzf", archive.path, "-C", directory.path, "sahara"])
        guard result.status == 0 else { throw .badArchive(result.output.isEmpty ? "tar failed" : result.output) }
        let binary = directory.appendingPathComponent("sahara")
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: binary.path, isDirectory: &isDirectory), !isDirectory.boolValue
        else { throw .badArchive("no sahara binary inside") }
        return binary
    }

    static func checkVersion(of binary: URL, is version: ReleaseVersion) throws(UpdateError) {
        do {
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        } catch {
            throw .fileSystem(error.localizedDescription)
        }
        let result = ProcessRunner.run(binary.path, ["--version"])
        guard result.status == 0, ReleaseVersion(result.output) == version else {
            throw .wrongVersion(expected: version, found: result.output)
        }
    }

    /// Copies `candidate` beside `binary`, then renames it over `binary` in one step.
    static func replace(_ binary: URL, with candidate: URL) throws(UpdateError) {
        let staged = binary.deletingLastPathComponent()
            .appendingPathComponent(".\(binary.lastPathComponent).update-\(UUID().uuidString)")
        do {
            try FileManager.default.copyItem(at: candidate, to: staged)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: staged.path)
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw .fileSystem(error.localizedDescription)
        }
        guard rename(staged.path, binary.path) == 0 else {
            let reason = String(cString: strerror(errno))
            try? FileManager.default.removeItem(at: staged)
            throw .fileSystem(reason)
        }
    }
}
