import Darwin
import Foundation

/// An advisory lock shared by every process in the App Group.
enum FileLock {
    /// With a timeout, `body` runs anyway once it passes, so a stuck process can't stop the others for good.
    static func withLock<T>(_ name: String, timeout: TimeInterval? = nil, _ body: () -> T) -> T {
        let path = AppGroup.containerURL.appendingPathComponent("\(name).lock").path
        let descriptor = open(path, O_CREAT | O_RDWR, 0o644)
        guard descriptor >= 0 else {
            return body()
        }
        defer {
            flock(descriptor, LOCK_UN)
            close(descriptor)
        }
        if let timeout {
            let deadline = Date().addingTimeInterval(timeout)
            while flock(descriptor, LOCK_EX | LOCK_NB) != 0, Date() < deadline {
                usleep(20_000)
            }
        } else {
            flock(descriptor, LOCK_EX)
        }
        return body()
    }
}
