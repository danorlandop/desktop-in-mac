import CoreGraphics
import Foundation

public enum Geometry {
    /// The display a window mostly sits on, or nil when it is on none of them.
    public static func display(for window: CGRect, in displays: [Display]) -> Display? {
        func overlap(_ display: Display) -> CGFloat {
            let shared = display.frame.intersection(window)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        guard let best = displays.max(by: { overlap($0) < overlap($1) }), overlap(best) > 0 else { return nil }
        return best
    }

    /// Finds a saved display among the connected ones. The UUID can change when a
    /// monitor moves to another port, so the hardware identity is the fallback.
    public static func counterpart(of saved: Display, in current: [Display]) -> Display? {
        if let exact = current.first(where: { $0.uuid == saved.uuid }) { return exact }
        if saved.isBuiltin { return current.first(where: \.isBuiltin) }
        let sameHardware = current.filter {
            !$0.isBuiltin && $0.vendor == saved.vendor && $0.model == saved.model && $0.serial == saved.serial
        }
        return sameHardware.count == 1 ? sameHardware[0] : nil
    }

    /// Where a window saved on `old` belongs on `new`: the same spot if the size is
    /// unchanged, otherwise scaled and kept fully on screen.
    public static func translate(_ window: CGRect, from old: CGRect, to new: CGRect) -> CGRect {
        let x = window.minX - old.minX
        let y = window.minY - old.minY
        if old.size == new.size || old.width <= 0 || old.height <= 0 {
            return CGRect(x: new.minX + x, y: new.minY + y, width: window.width, height: window.height)
        }
        let scaleX = new.width / old.width
        let scaleY = new.height / old.height
        let width = min((window.width * scaleX).rounded(), new.width)
        let height = min((window.height * scaleY).rounded(), new.height)
        let left = min(max((x * scaleX).rounded(), 0), new.width - width)
        let top = min(max((y * scaleY).rounded(), 0), new.height - height)
        return CGRect(x: new.minX + left, y: new.minY + top, width: width, height: height)
    }

    public static func nearlyEqual(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 2) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }
}
