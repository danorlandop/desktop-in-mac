import CoreGraphics
import Foundation

/// A connected display. Frames use global coordinates with a top-left origin.
public struct Display: Codable, Equatable, Sendable {
    public var uuid: String
    public var isBuiltin: Bool
    public var vendor: UInt32
    public var model: UInt32
    public var serial: UInt32
    public var frame: CGRect

    public init(uuid: String, isBuiltin: Bool, vendor: UInt32, model: UInt32, serial: UInt32, frame: CGRect) {
        self.uuid = uuid
        self.isBuiltin = isBuiltin
        self.vendor = vendor
        self.model = model
        self.serial = serial
        self.frame = frame
    }
}

/// What identifies a window, both when it is saved and when it is looked up again.
public struct WindowIdentity: Codable, Equatable, Sendable {
    public var appID: String
    /// Identifies one run of the app; window numbers only mean something within it.
    public var appSession: String?
    public var windowNumber: UInt32?
    public var title: String

    public init(appID: String, appSession: String?, windowNumber: UInt32?, title: String) {
        self.appID = appID
        self.appSession = appSession
        self.windowNumber = windowNumber
        self.title = title
    }
}

public struct SavedWindow: Codable, Equatable, Sendable {
    public var identity: WindowIdentity
    public var displayUUID: String
    /// Global frame at the time of saving.
    public var frame: CGRect

    public init(identity: WindowIdentity, displayUUID: String, frame: CGRect) {
        self.identity = identity
        self.displayUUID = displayUUID
        self.frame = frame
    }
}

public struct Layout: Codable, Equatable, Sendable {
    public var savedAt: Date
    public var displays: [Display]
    public var windows: [SavedWindow]

    public init(savedAt: Date, displays: [Display], windows: [SavedWindow]) {
        self.savedAt = savedAt
        self.displays = displays
        self.windows = windows
    }

    /// Builds a layout, assigning each window to the display it mostly sits on.
    public init(savedAt: Date, displays: [Display], windows: [(identity: WindowIdentity, frame: CGRect)]) {
        self.init(savedAt: savedAt, displays: displays, windows: windows.compactMap { window in
            guard let display = Geometry.display(for: window.frame, in: displays) else { return nil }
            return SavedWindow(identity: window.identity, displayUUID: display.uuid, frame: window.frame)
        })
    }

    /// True when every external monitor in this layout is connected.
    public func monitorsConnected(in current: [Display]) -> Bool {
        let externals = displays.filter { !$0.isBuiltin }
        return !externals.isEmpty && externals.allSatisfy { Geometry.counterpart(of: $0, in: current) != nil }
    }
}
