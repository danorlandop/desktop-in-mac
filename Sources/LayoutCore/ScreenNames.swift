import Foundation

/// Names the user has given to their screens.
public struct ScreenNames: Codable, Equatable, Sendable {
    private struct Entry: Codable, Equatable, Sendable {
        var display: Display
        var name: String
    }

    private var entries: [Entry] = []

    public init() {}

    /// The chosen name, or nil when the screen hasn't been named.
    public func name(for display: Display, connected: [Display]) -> String? {
        index(of: display, connected: connected).map { entries[$0].name }
    }

    /// A blank name goes back to the default.
    public mutating func setName(_ name: String, for display: Display, connected: [Display]) {
        if let index = index(of: display, connected: connected) { entries.remove(at: index) }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { entries.append(Entry(display: display, name: trimmed)) }
    }

    private func index(of display: Display, connected: [Display]) -> Int? {
        if let exact = entries.firstIndex(where: { $0.display.uuid == display.uuid }) { return exact }
        // The same monitor on another port. A name whose own screen is connected is
        // already taken, which keeps two identical monitors apart.
        let unclaimed = entries.map(\.display).filter { named in !connected.contains { $0.uuid == named.uuid } }
        guard let match = Geometry.counterpart(of: display, in: unclaimed) else { return nil }
        return entries.firstIndex { $0.display.uuid == match.uuid }
    }
}
