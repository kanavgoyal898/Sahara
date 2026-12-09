/// Why `sahara update` couldn't finish. The installed binary is untouched in every case.
public enum UpdateError: Error, Equatable, CustomStringConvertible {
    case network(String)
    case noRelease
    case checksumMismatch
    case badArchive(String)
    case wrongVersion(expected: ReleaseVersion, found: String)
    case notWritable(String)
    case fileSystem(String)
    case commandFailed(String)

    public var description: String {
        switch self {
        case .network(let detail): "Couldn't reach GitHub: \(detail)"
        case .noRelease: "No published release found."
        case .checksumMismatch: "The download doesn't match its published checksum, so it wasn't installed."
        case .badArchive(let detail): "The release archive is broken: \(detail)"
        case .wrongVersion(let expected, let found):
            "The downloaded binary reports version '\(found)', not \(expected), so it wasn't installed."
        case .notWritable(let directory):
            "Can't write to \(directory). Run 'sudo sahara update', or reinstall with the install script."
        case .fileSystem(let detail): "Couldn't replace the binary: \(detail)"
        case .commandFailed(let detail): detail
        }
    }
}
