import AppKit
import ApplicationServices
import LayoutCore

/// An open window that can be read and moved.
struct OpenWindow {
    let app: AXUIElement
    let element: AXUIElement
    let identity: WindowIdentity
    let isFullScreen: Bool

    var frame: CGRect? {
        guard let position = element.value(kAXPositionAttribute, .cgPoint, CGPoint.zero),
              let size = element.value(kAXSizeAttribute, .cgSize, CGSize.zero) else { return nil }
        return CGRect(origin: position, size: size)
    }

    func setFrame(_ frame: CGRect) {
        // Some apps animate or misplace windows while this accessibility mode is on.
        let enhanced = "AXEnhancedUserInterface"
        let wasEnhanced = app.attribute(enhanced) as? Bool == true
        if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced as CFString, kCFBooleanFalse) }
        defer { if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced as CFString, kCFBooleanTrue) } }

        // Size goes first and last: macOS limits it to the screen the window is on.
        element.set(kAXSizeAttribute, .cgSize, frame.size)
        element.set(kAXPositionAttribute, .cgPoint, frame.origin)
        element.set(kAXSizeAttribute, .cgSize, frame.size)
    }
}

enum Windows {
    /// All standard windows of regular apps. Can block briefly on unresponsive apps.
    static func open() -> [OpenWindow] {
        // Applies to every accessibility call made by this process.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated }
            .flatMap(windows(of:))
    }

    private static func windows(of app: NSRunningApplication) -> [OpenWindow] {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        guard let elements = appElement.attribute(kAXWindowsAttribute) as? [AXUIElement] else { return [] }
        let session = app.launchDate.map { "\(app.processIdentifier)-\(Int($0.timeIntervalSince1970))" }
        return elements
            .filter { $0.attribute(kAXSubroleAttribute) as? String == kAXStandardWindowSubrole }
            .map { element in
                OpenWindow(app: appElement,
                           element: element,
                           identity: WindowIdentity(
                               appID: app.bundleIdentifier ?? app.localizedName ?? "unknown",
                               appSession: session,
                               windowNumber: windowNumber(of: element),
                               title: element.attribute(kAXTitleAttribute) as? String ?? ""),
                           isFullScreen: element.attribute("AXFullScreen") as? Bool == true)
            }
            // The system lists the frontmost window first; use a stable order instead.
            .sorted { ($0.identity.windowNumber ?? 0) < ($1.identity.windowNumber ?? 0) }
    }

    /// Undocumented but long-standing call, the only exact way to recognise a window.
    /// Looked up at run time so that, if Apple removes it, matching falls back to titles.
    private typealias GetWindow = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    private static let getWindow: GetWindow? = {
        let anyLibrary = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        return dlsym(anyLibrary, "_AXUIElementGetWindow").map { unsafeBitCast($0, to: GetWindow.self) }
    }()

    private static func windowNumber(of element: AXUIElement) -> UInt32? {
        var number: CGWindowID = 0
        guard let getWindow, getWindow(element, &number) == .success, number != 0 else { return nil }
        return number
    }
}

extension AXUIElement {
    func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success ? value : nil
    }

    func value<T>(_ name: String, _ type: AXValueType, _ initial: T) -> T? {
        guard let raw = attribute(name), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var result = initial
        let copied = withUnsafeMutablePointer(to: &result) { AXValueGetValue(raw as! AXValue, type, $0) }
        return copied ? result : nil
    }

    func set<T>(_ name: String, _ type: AXValueType, _ value: T) {
        guard let wrapped = withUnsafePointer(to: value, { AXValueCreate(type, $0) }) else { return }
        AXUIElementSetAttributeValue(self, name as CFString, wrapped)
    }
}
