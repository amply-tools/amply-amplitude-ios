import Foundation

/// Follows Amplitude's user id into Amply, checked on every event.
///
/// | known to the plugin        | now      | action               |
/// |----------------------------|----------|----------------------|
/// | nothing                    | empty    | nothing              |
/// | nothing / A / empty        | B ≠ known| `setUserId(B)`       |
/// | A                          | empty    | `setUserId(nil)`     |
/// | same                       | same     | nothing              |
///
/// Only an event whose own user id is Amplitude's current one counts: otherwise the id moved while
/// the event was in the pipeline, and the event goes out under the user already known.
///
/// Amplitude changing the user marks the id as changed, and the next event that passes the check
/// delivers the current id even when it equals the known one. That covers a logout and a login as
/// the same user with no event between them, where the host's own `Amply.setUserId(nil)` would
/// otherwise leave Amply logged out. Two signals mark it: `userIdChanged()` (Amplitude's
/// `onUserIdChanged`), and an event whose device id differs from the previous event's — `reset()`
/// always makes a new device id, and the event carries it in pipeline order. The mark sends
/// nothing itself: events made before the change are still in the pipeline. A repeated id costs
/// nothing in Amply.
final class IdentitySync {
    enum Decision: Equatable {
        case keep
        case mismatch
        case deliver(String?)
    }

    private enum Known: Equatable {
        case unknown
        case user(String?)
    }

    private let lock = NSLock()
    private var known = Known.unknown
    private var isChanged = false
    private var lastDeviceId: String?

    func userIdChanged() {
        lock.lock()
        isChanged = true
        lock.unlock()
    }

    func reconcile(eventUserId: String?, currentUserId: String?, eventDeviceId: String? = nil) -> Decision {
        noteDeviceId(Self.normalized(eventDeviceId))
        let current = Self.normalized(currentUserId)
        guard Self.normalized(eventUserId) == current else { return .mismatch }
        lock.lock()
        defer { lock.unlock() }
        let wasChanged = isChanged
        isChanged = false
        if !wasChanged && (known == .user(current) || (known == .unknown && current == nil)) {
            return .keep
        }
        known = .user(current)
        return .deliver(current)
    }

    private func noteDeviceId(_ deviceId: String?) {
        guard let deviceId = deviceId else { return }
        lock.lock()
        defer { lock.unlock() }
        if let last = lastDeviceId, last != deviceId { isChanged = true }
        lastDeviceId = deviceId
    }

    /// `setUserId` must never see an empty string: that is nobody.
    private static func normalized(_ userId: String?) -> String? {
        guard let userId = userId, !userId.isEmpty else { return nil }
        return userId
    }
}
