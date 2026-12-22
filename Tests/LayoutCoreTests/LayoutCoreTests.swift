import XCTest
@testable import LayoutCore

final class LayoutCoreTests: XCTestCase {
    let laptop = Display(uuid: "L", isBuiltin: true, vendor: 1, model: 1, serial: 0,
                         frame: CGRect(x: 0, y: 0, width: 1512, height: 982))
    let monitor = Display(uuid: "M", isBuiltin: false, vendor: 2, model: 7, serial: 9,
                          frame: CGRect(x: 1512, y: -200, width: 2560, height: 1440))

    func window(_ app: String, _ title: String = "", number: UInt32? = nil, session: String? = "s") -> WindowIdentity {
        WindowIdentity(appID: app, appSession: session, windowNumber: number, title: title)
    }

    func pairs(_ saved: [WindowIdentity], _ open: [WindowIdentity]) -> [[Int]] {
        RestorePlan.match(saved: saved, open: open).map { [$0.saved, $0.open] }
    }

    // MARK: Matching

    func testSameWindowIsRecognisedEvenIfTitlesSwapped() {
        XCTAssertEqual(pairs([window("web", "Mail", number: 1), window("web", "News", number: 2)],
                             [window("web", "News", number: 1), window("web", "Mail", number: 2)]),
                       [[0, 0], [1, 1]])
    }

    func testWindowNumbersFromAnEarlierRunAreIgnored() {
        XCTAssertEqual(pairs([window("web", "Mail", number: 1, session: "old"), window("web", "News", number: 2, session: "old")],
                             [window("web", "News", number: 1, session: "new"), window("web", "Mail", number: 2, session: "new")]),
                       [[0, 1], [1, 0]])
    }

    func testExactTitleWinsOverOrderAndLeftoversPairUp() {
        XCTAssertEqual(pairs([window("web", "Gone"), window("web", "News")],
                             [window("web", "News"), window("web", "Fresh")]),
                       [[0, 1], [1, 0]])
    }

    func testNeverMatchesAcrossAppsAndSkipsClosedOnes() {
        XCTAssertEqual(pairs([window("a", "Same"), window("b", "Same")], [window("b", "Same")]), [[1, 0]])
    }

    // MARK: Displays and geometry

    func testWindowBelongsToTheDisplayItMostlyCovers() {
        XCTAssertEqual(Geometry.display(for: CGRect(x: 1400, y: 0, width: 800, height: 600), in: [laptop, monitor]), monitor)
        XCTAssertNil(Geometry.display(for: CGRect(x: 9000, y: 0, width: 10, height: 10), in: [laptop, monitor]))
    }

    func testMonitorIsFoundOnAnotherPortButADifferentOneIsNot() {
        var otherPort = monitor
        otherPort.uuid = "M2"
        XCTAssertEqual(Geometry.counterpart(of: monitor, in: [laptop, otherPort]), otherPort)
        var different = otherPort
        different.model = 8
        XCTAssertNil(Geometry.counterpart(of: monitor, in: [laptop, different]))
    }

    func testWindowFollowsAMonitorThatMoved() {
        let frame = CGRect(x: 1612, y: -100, width: 900, height: 700)
        let moved = CGRect(x: -2560, y: 0, width: 2560, height: 1440)
        XCTAssertEqual(Geometry.translate(frame, from: monitor.frame, to: moved),
                       CGRect(x: -2460, y: 100, width: 900, height: 700))
    }

    func testWindowIsScaledAndKeptOnScreenWhenResolutionChanges() {
        let half = CGRect(x: 0, y: 0, width: 1280, height: 720)
        XCTAssertEqual(Geometry.translate(CGRect(x: 1512 + 1280, y: -200, width: 1280, height: 1440), from: monitor.frame, to: half),
                       CGRect(x: 640, y: 0, width: 640, height: 720))
        let overhanging = CGRect(x: 1512 + 2400, y: -200, width: 1000, height: 400)
        XCTAssertTrue(half.contains(Geometry.translate(overhanging, from: monitor.frame, to: half)))
    }

    // MARK: Plan

    func testPlanSkipsWindowsWhoseDisplayIsMissing() {
        let onLaptop = CGRect(x: 10, y: 40, width: 500, height: 500)
        let layout = Layout(savedAt: Date(), displays: [laptop, monitor], windows: [
            (window("a"), onLaptop),
            (window("b"), CGRect(x: 2000, y: 0, width: 500, height: 500)),
        ])
        XCTAssertEqual(RestorePlan.make(layout: layout, open: [window("b"), window("a")], displays: [laptop]),
                       [Move(windowIndex: 1, target: onLaptop)])
        XCTAssertFalse(layout.monitorsConnected(in: [laptop]))
        XCTAssertTrue(layout.monitorsConnected(in: [laptop, monitor]))
    }

    // MARK: Reconnecting

    func testRestoresOncePerReconnect() {
        var tracker = ReconnectTracker()
        tracker.screensChanged(monitorsConnected: true)
        XCTAssertFalse(tracker.settled(monitorsConnected: true), "nothing was unplugged")
        tracker.screensChanged(monitorsConnected: false)
        XCTAssertFalse(tracker.settled(monitorsConnected: false))
        tracker.screensChanged(monitorsConnected: true)
        XCTAssertTrue(tracker.settled(monitorsConnected: true))
        XCTAssertFalse(tracker.settled(monitorsConnected: true))
    }

    func testBriefDisconnectAndWakeCount() {
        var tracker = ReconnectTracker()
        tracker.screensChanged(monitorsConnected: false)
        tracker.screensChanged(monitorsConnected: true)
        XCTAssertTrue(tracker.settled(monitorsConnected: true))
        tracker.wokeUp()
        XCTAssertTrue(tracker.settled(monitorsConnected: true))
    }

    // MARK: Screen names

    func testNamesStickToTheirScreen() throws {
        var names = ScreenNames()
        names.setName("  Studio ", for: monitor, connected: [laptop, monitor])
        XCTAssertEqual(names.name(for: monitor, connected: [laptop]), "Studio", "kept while unplugged")
        XCTAssertNil(names.name(for: laptop, connected: [laptop, monitor]))

        var otherPort = monitor
        otherPort.uuid = "M2"
        XCTAssertEqual(names.name(for: otherPort, connected: [laptop, otherPort]), "Studio")
        XCTAssertNil(names.name(for: otherPort, connected: [monitor, otherPort]), "an identical second monitor")

        let reloaded = try JSONDecoder().decode(ScreenNames.self, from: JSONEncoder().encode(names))
        XCTAssertEqual(reloaded, names)

        names.setName("Desk", for: otherPort, connected: [laptop, otherPort])
        XCTAssertEqual(names.name(for: monitor, connected: [monitor]), "Desk", "renamed, not duplicated")
        names.setName(" ", for: monitor, connected: [monitor])
        XCTAssertNil(names.name(for: monitor, connected: [monitor]))
    }

    // MARK: Storage

    func testLayoutSurvivesSavingAndLoading() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = LayoutStore(url: folder.appendingPathComponent("nested/layout.json"))
        XCTAssertNil(try store.load())
        let layout = Layout(savedAt: Date(timeIntervalSinceReferenceDate: 1000), displays: [laptop, monitor], windows: [
            (window("a", "Título", number: 4), CGRect(x: 1, y: 2, width: 3, height: 4)),
        ])
        try store.save(layout)
        XCTAssertEqual(try store.load(), layout)
    }
}
