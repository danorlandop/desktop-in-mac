import AppKit
import Foundation
import ColorSync
import LayoutCore

public enum Displays {
    public static func current() -> [Display] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map { id in
            Display(uuid: uuid(of: id),
                    isBuiltin: CGDisplayIsBuiltin(id) != 0,
                    vendor: CGDisplayVendorNumber(id),
                    model: CGDisplayModelNumber(id),
                    serial: CGDisplaySerialNumber(id),
                    frame: CGDisplayBounds(id))
        }
    }

    /// The names macOS shows for the connected displays, by UUID.
    @MainActor
    public static func systemNames() -> [String: String] {
        var names: [String: String] = [:]
        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID else { continue }
            names[uuid(of: id)] = screen.localizedName
        }
        return names
    }

    private static func uuid(of id: CGDirectDisplayID) -> String {
        CGDisplayCreateUUIDFromDisplayID(id)
            .flatMap { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String? } ?? "display-\(id)"
    }
}
