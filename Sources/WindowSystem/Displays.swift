import CoreGraphics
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
            let uuid = CGDisplayCreateUUIDFromDisplayID(id)
                .flatMap { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String? }
            return Display(uuid: uuid ?? "display-\(id)",
                           isBuiltin: CGDisplayIsBuiltin(id) != 0,
                           vendor: CGDisplayVendorNumber(id),
                           model: CGDisplayModelNumber(id),
                           serial: CGDisplaySerialNumber(id),
                           frame: CGDisplayBounds(id))
        }
    }
}
