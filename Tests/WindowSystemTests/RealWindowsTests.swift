import AppKit
import XCTest
import LayoutCore
@testable import WindowSystem

/// Moves real TextEdit windows, so it only runs when asked to: REAL_WINDOWS=1 swift test
final class RealWindowsTests: XCTestCase {
    func testMovedWindowsReturnToTheirSavedPlaces() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["REAL_WINDOWS"] == "1", "REAL_WINDOWS is not set")
        try XCTSkipUnless(LayoutEngine.isTrusted(), "no Accessibility permission")

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = ["one.txt", "two.txt"].map { folder.appendingPathComponent($0) }
        for file in files { try Data("hello".utf8).write(to: file) }
        let opener = Process()
        opener.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        opener.arguments = ["-a", "TextEdit"] + files.map(\.path)
        try opener.run()
        opener.waitUntilExit()

        func textEdit() -> [OpenWindow] {
            Windows.open().filter { $0.identity.appID == "com.apple.TextEdit" && $0.identity.title.contains(".txt") }
        }
        let deadline = Date().addingTimeInterval(30)
        while textEdit().count < 2, Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        let windows = textEdit()
        XCTAssertEqual(windows.count, 2)
        XCTAssertTrue(windows.allSatisfy { $0.identity.windowNumber != nil }, "exact window matching is unavailable")

        let homes = [CGRect(x: 60, y: 80, width: 420, height: 320), CGRect(x: 500, y: 200, width: 380, height: 300)]
        for (window, home) in zip(windows, homes) { window.setFrame(home) }
        Thread.sleep(forTimeInterval: 1)

        var layout = LayoutEngine.capture()
        layout.windows.removeAll { $0.identity.appID != "com.apple.TextEdit" }
        XCTAssertEqual(layout.windows.count, 2)

        // What macOS does on unplugging: everything is piled up and resized.
        for window in windows { window.setFrame(CGRect(x: 20, y: 50, width: 300, height: 250)) }
        Thread.sleep(forTimeInterval: 1)

        XCTAssertEqual(LayoutEngine.restore(layout), RestoreResult(found: 2, placed: 2))
        for (window, home) in zip(windows, homes) {
            let frame = try XCTUnwrap(window.frame)
            XCTAssertTrue(Geometry.nearlyEqual(frame, home), "\(frame) should be \(home)")
        }
    }
}
