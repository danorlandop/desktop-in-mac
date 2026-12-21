/// Decides when a reconnect has happened. Screen changes arrive in bursts, so a
/// disconnect is remembered until the screens settle, even if it was very brief.
public struct ReconnectTracker: Sendable {
    private var sawDisconnect = false

    public init() {}

    /// Call on every screen change, before waiting for things to settle.
    public mutating func screensChanged(monitorsConnected: Bool) {
        if !monitorsConnected { sawDisconnect = true }
    }

    /// Windows may have been shuffled while asleep, so waking counts as a reconnect.
    public mutating func wokeUp() {
        sawDisconnect = true
    }

    /// Call once settled. Returns true once per reconnect.
    public mutating func settled(monitorsConnected: Bool) -> Bool {
        guard monitorsConnected, sawDisconnect else { return false }
        sawDisconnect = false
        return true
    }
}
