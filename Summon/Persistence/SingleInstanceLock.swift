import Foundation
import Darwin

/// Process-level advisory file lock preventing `Summon` (App Store) and `Summon Direct`
/// from simultaneously mutating the same unified `store.json`.
///
/// Uses kernel-managed POSIX `flock(LOCK_EX | LOCK_NB)`, which is automatically released
/// by macOS even if the owning process terminates abnormally.
public final class SingleInstanceLock: @unchecked Sendable {
    public let lockFileURL: URL
    private var fileDescriptor: Int32 = -1

    public init(baseDirectory: URL) {
        self.lockFileURL = baseDirectory.appendingPathComponent(".summon.lock", isDirectory: false)
    }

    deinit {
        release()
    }

    /// Attempts to acquire the exclusive non-blocking lock.
    /// Returns `true` if acquired (safe to proceed), or `false` if another live Summon instance holds it.
    public func tryAcquire() -> Bool {
        guard fileDescriptor < 0 else { return true }

        let fm = FileManager.default
        let dir = lockFileURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(
                at: dir,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }

        let fd = open(lockFileURL.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard fd >= 0 else {
            // If we cannot open the lock file at all, fail open rather than blocking launch
            // (persistence errors will be surfaced normally by CanvasStorePersistence).
            return true
        }

        if flock(fd, LOCK_EX | LOCK_NB) == 0 {
            self.fileDescriptor = fd
            // Record current PID for debugging convenience
            ftruncate(fd, 0)
            let pidString = "\(ProcessInfo.processInfo.processIdentifier)\n"
            _ = pidString.withCString { ptr in
                write(fd, ptr, strlen(ptr))
            }
            return true
        } else {
            close(fd)
            return false
        }
    }

    public func release() {
        guard fileDescriptor >= 0 else { return }
        flock(fileDescriptor, LOCK_UN)
        close(fileDescriptor)
        fileDescriptor = -1
    }
}
