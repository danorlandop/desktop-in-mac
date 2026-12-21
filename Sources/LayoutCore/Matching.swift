import CoreGraphics
import Foundation

public struct Move: Equatable, Sendable {
    /// Index into the open windows passed to `RestorePlan.make`.
    public var windowIndex: Int
    public var target: CGRect
}

public enum RestorePlan {
    /// Pairs saved windows with open ones and works out where each should go.
    /// Windows whose display is not connected are left alone.
    public static func make(layout: Layout, open: [WindowIdentity], displays: [Display]) -> [Move] {
        match(saved: layout.windows.map(\.identity), open: open).compactMap { savedIndex, openIndex in
            let window = layout.windows[savedIndex]
            guard let old = layout.displays.first(where: { $0.uuid == window.displayUUID }),
                  let new = Geometry.counterpart(of: old, in: displays) else { return nil }
            return Move(windowIndex: openIndex,
                        target: Geometry.translate(window.frame, from: old.frame, to: new.frame))
        }
    }

    /// Matches within each app, most certain evidence first: the very same window,
    /// then the same title, then whatever is left, in order.
    static func match(saved: [WindowIdentity], open: [WindowIdentity]) -> [(saved: Int, open: Int)] {
        var pairs: [(saved: Int, open: Int)] = []
        var freeSaved = Array(saved.indices)
        var freeOpen = Array(open.indices)

        func pass(_ isMatch: (WindowIdentity, WindowIdentity) -> Bool) {
            for s in freeSaved {
                guard let position = freeOpen.firstIndex(where: {
                    saved[s].appID == open[$0].appID && isMatch(saved[s], open[$0])
                }) else { continue }
                pairs.append((s, freeOpen.remove(at: position)))
                freeSaved.removeAll { $0 == s }
            }
        }

        pass { $0.windowNumber != nil && $0.windowNumber == $1.windowNumber
            && $0.appSession != nil && $0.appSession == $1.appSession }
        pass { !$0.title.isEmpty && $0.title == $1.title }
        pass { _, _ in true }
        return pairs.sorted { $0.saved < $1.saved }
    }
}
