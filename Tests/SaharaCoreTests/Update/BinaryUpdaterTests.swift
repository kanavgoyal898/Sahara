import CryptoKit
import Foundation
import Testing

@testable import SaharaCore

/// Serves release assets from a local folder laid out as `v<version>/<asset>`.
struct FolderReleaseSource: ReleaseSource {
    let root: URL
    let latest: ReleaseVersion

    func latestVersion() throws(UpdateError) -> ReleaseVersion { latest }

    func download(_ asset: String, of version: ReleaseVersion, to destination: URL) throws(UpdateError) {
        do {
            try FileManager.default.copyItem(
                at: root.appendingPathComponent("v\(version)").appendingPathComponent(asset), to: destination)
        } catch {
            throw .network("not found: \(asset)")
        }
    }
}

@Suite("Binary updater")
struct BinaryUpdaterTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("sahara-update-tests-\(UUID().uuidString)")
    let version = ReleaseVersion(0, 9, 0)

    var installDirectory: URL { root.appendingPathComponent("bin") }
    var installed: URL { installDirectory.appendingPathComponent("sahara") }

    func write(_ text: String, to url: URL, mode: Int = 0o644) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
    }

    func script(printing version: String) -> String { "#!/bin/sh\necho \(version)\n" }

    /// Publishes a release whose `sahara` prints `reports`, optionally with a wrong checksum
    /// or without the binary.
    func publish(reports: String? = nil, badChecksum: Bool = false, includeBinary: Bool = true) throws {
        let staging = root.appendingPathComponent("staging")
        try write(script(printing: reports ?? version.description), to: staging.appendingPathComponent("sahara"))
        try write("MIT", to: staging.appendingPathComponent("LICENSE"))
        let release = root.appendingPathComponent("releases/v\(version)")
        try FileManager.default.createDirectory(at: release, withIntermediateDirectories: true)
        let archive = release.appendingPathComponent(BinaryUpdater.archiveName(for: version))
        let tar = Process()
        tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        tar.arguments =
            ["-czf", archive.path, "-C", staging.path] + (includeBinary ? ["sahara", "LICENSE"] : ["LICENSE"])
        try tar.run()
        tar.waitUntilExit()
        #expect(tar.terminationStatus == 0)

        let digest = SHA256.hash(data: try Data(contentsOf: archive)).map { String(format: "%02x", $0) }.joined()
        let published = badChecksum ? String(repeating: "0", count: 64) : digest
        try write("\(published)  \(archive.lastPathComponent)\n", to: URL(fileURLWithPath: archive.path + ".sha256"))
    }

    func updater() -> BinaryUpdater {
        BinaryUpdater(source: FolderReleaseSource(root: root.appendingPathComponent("releases"), latest: version))
    }

    func installedText() throws -> String { try String(contentsOf: installed, encoding: .utf8) }

    func leftovers() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: installDirectory.path).filter { $0 != "sahara" }
    }

    @Test func replacesTheBinaryInPlace() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(script(printing: "0.5.2"), to: installed, mode: 0o755)
        try publish()

        try updater().install(version, over: installed)

        #expect(try installedText() == script(printing: "0.9.0"))
        let mode = try FileManager.default.attributesOfItem(atPath: installed.path)[.posixPermissions] as? Int
        #expect(mode == 0o755)
        #expect(try leftovers().isEmpty)
    }

    @Test func refusesADownloadThatDoesNotMatchItsChecksum() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(script(printing: "0.5.2"), to: installed, mode: 0o755)
        try publish(badChecksum: true)

        #expect(throws: UpdateError.checksumMismatch) { try updater().install(version, over: installed) }
        #expect(try installedText() == script(printing: "0.5.2"))
        #expect(try leftovers().isEmpty)
    }

    @Test func refusesABinaryThatReportsTheWrongVersion() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(script(printing: "0.5.2"), to: installed, mode: 0o755)
        try publish(reports: "0.8.0")

        #expect(throws: UpdateError.wrongVersion(expected: version, found: "0.8.0")) {
            try updater().install(version, over: installed)
        }
        #expect(try installedText() == script(printing: "0.5.2"))
    }

    @Test func refusesAnArchiveWithoutTheBinary() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(script(printing: "0.5.2"), to: installed, mode: 0o755)
        try publish(includeBinary: false)

        #expect(throws: UpdateError.self) { try updater().install(version, over: installed) }
        #expect(try installedText() == script(printing: "0.5.2"))
    }

    @Test func reportsAMissingRelease() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(script(printing: "0.5.2"), to: installed, mode: 0o755)

        #expect(throws: UpdateError.self) { try updater().install(version, over: installed) }
        #expect(try installedText() == script(printing: "0.5.2"))
    }

    @Test func needsAWritableDirectory() throws {
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: installDirectory.path)
            try? FileManager.default.removeItem(at: root)
        }
        try write(script(printing: "0.5.2"), to: installed, mode: 0o755)
        try publish()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: installDirectory.path)

        #expect(throws: UpdateError.notWritable(installDirectory.path)) {
            try updater().install(version, over: installed)
        }
        #expect(try installedText() == script(printing: "0.5.2"))
    }
}
