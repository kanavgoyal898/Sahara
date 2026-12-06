import Foundation

/// Ensures only one Sahara session heats at a time, so a scheduled warm-up
/// can't stack on top of one you started by hand.
///
/// Uses an advisory `flock`, which the system releases if the process dies.
public final class InstanceLock: @unchecked Sendable {
    private let descriptor: Int32

    private init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    /// The per-user lock file. `$TMPDIR` is private to each user on macOS.
    public static var defaultURL: URL {
        URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("sahara-session.lock")
    }

    /// Takes the lock, or returns `nil` if another process holds it.
    public static func acquire(at url: URL = defaultURL) -> InstanceLock? {
        let descriptor = open(url.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return nil }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            return nil
        }
        return InstanceLock(descriptor: descriptor)
    }

    deinit {
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }
}
