import ApplicationServices
import Foundation
import LayoutCore

public struct RestoreResult: Equatable, Sendable {
    /// Windows from the layout that are open and on a connected display.
    public var found: Int
    /// Of those, how many ended up where they belong.
    public var placed: Int
}

/// Captures and restores layouts. Calls block, so run them off the main thread.
public enum LayoutEngine {
    public static func isTrusted(prompt: Bool = false) -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": prompt] as CFDictionary)
    }

    public static func capture() -> Layout {
        let windows = Windows.open().filter { !$0.isFullScreen }.compactMap { window in
            window.frame.map { (identity: window.identity, frame: $0) }
        }
        return Layout(savedAt: Date(), displays: Displays.current(), windows: windows)
    }

    public static func restore(_ layout: Layout) -> RestoreResult {
        let open = Windows.open()
        let moves = RestorePlan.make(layout: layout, open: open.map(\.identity), displays: Displays.current())
            .filter { !open[$0.windowIndex].isFullScreen }

        func misplaced() -> [Move] {
            moves.filter { move in
                guard let frame = open[move.windowIndex].frame else { return true }
                return !Geometry.nearlyEqual(frame, move.target)
            }
        }

        // Some apps react late to a new screen and move themselves, so check once more.
        for _ in 0..<2 {
            let pending = misplaced()
            if pending.isEmpty { break }
            for move in pending { open[move.windowIndex].setFrame(move.target) }
            Thread.sleep(forTimeInterval: 1)
        }
        return RestoreResult(found: moves.count, placed: moves.count - misplaced().count)
    }
}
