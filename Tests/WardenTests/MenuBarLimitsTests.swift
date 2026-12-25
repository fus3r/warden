import XCTest
@testable import Warden
@testable import WardenCore

final class MenuBarLimitsTests: XCTestCase {
    private let now = Date()

    private func limit(_ id: String, _ provider: AgentProvider, _ used: Double, minutes: Int = 10_080, scope: String? = nil,
                       account: String? = nil, age: TimeInterval = 0) -> UsageWindow {
        UsageWindow(id: id, provider: provider, label: "", usedPercent: used, resetsAt: now.addingTimeInterval(3600),
                    observedAt: now.addingTimeInterval(-age), evidence: .provider, minutes: minutes, scope: scope, account: account)
    }

    /// Two Codex accounts and an Antigravity plan beside Claude, whose limit on one model is the fullest of its own.
    private var windows: [UsageWindow] {
        [limit("ag", .antigravity, 83, minutes: 300, scope: "Gemini"), limit("c5", .claude, 71, minutes: 300), limit("c7", .claude, 62),
         limit("fable", .claude, 94, scope: "Fable"), limit("plus", .codex, 95, account: "plus"), limit("x7", .codex, 100)]
    }

    private func shown(_ windows: [UsageWindow], _ chosen: [String], remaining: Bool = false) -> [String] {
        MenuBarLimits.shown(windows, chosen: chosen, remaining: remaining, now: now).map(\.text)
    }

    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "WardenMenuBarTests"))
        defaults.removePersistentDomain(forName: "WardenMenuBarTests")
        defer { defaults.removePersistentDomain(forName: "WardenMenuBarTests") }
        try body(defaults)
    }

    func testClaudeAndCodexShowUntilSomethingIsChosen() throws {
        try withDefaults { defaults in
            // The default accounts, by the limits the menu calls Claude and Codex: Fable's has a row of its own.
            XCTAssertEqual(shown(windows, MenuBarLimits.chosen(windows, defaults: defaults)), ["Claude 71%", "Codex 100%"])
            // A single subscription needs no name, and without a default account another one stands in.
            XCTAssertEqual(shown([windows[1]], MenuBarLimits.chosen([windows[1]], defaults: defaults)), ["71%"])
            XCTAssertEqual(MenuBarLimits.chosen([windows[4]], defaults: defaults), ["Codex/plus"])
            defaults.set(["Codex/plus", "Antigravity/"], forKey: "menuBarLimits")
            XCTAssertEqual(shown(windows, MenuBarLimits.chosen(windows, defaults: defaults)), ["Gemini 83%", "plus 95%"])
            defaults.set([String](), forKey: "menuBarLimits")
            XCTAssertEqual(MenuBarLimits.chosen(windows, defaults: defaults), [])
        }
    }

    func testALimitChosenInAnEarlierBuildStays() throws {
        try withDefaults { defaults in
            defaults.set("c7", forKey: "menuBarWindow")
            XCTAssertEqual(shown(windows, MenuBarLimits.chosen(windows, defaults: defaults)), ["62%"])
            // The fullest one was the default then, as Claude and Codex are now.
            defaults.set("highest", forKey: "menuBarWindow")
            XCTAssertEqual(MenuBarLimits.chosen(windows, defaults: defaults), ["Claude/", "Codex/"])
        }
    }

    func testAnOldReadingIsLeftOutInsteadOfAnotherLimitTakingItsPlace() {
        let stale = [limit("c5", .claude, 71, minutes: 300, age: 3600), limit("x7", .codex, 10)]
        XCTAssertEqual(shown(stale, ["Claude/", "Codex/"]), ["Codex 10%"])
        XCTAssertEqual(shown(stale, ["c5"]), [])
    }

    func testTwoRowsFitBesideTheNotchAndTakeLessWidthThanOneLine() {
        let limits = MenuBarLimits.shown(windows, chosen: ["Claude/", "Codex/"], remaining: false, now: now)
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        let line = (" 4 · " + limits.map(\.text).joined(separator: " · ")) as NSString
        // From a 14-inch display scaled to its largest text up to its smallest.
        for room: CGFloat in [22, 32, 38] {
            let picture = MenuBarLimits.picture(Lantern.image(.working), count: "4", limits: limits, font: font, room: room)
            XCTAssertLessThanOrEqual(picture.size.height, room)
            XCTAssertLessThan(picture.size.width, 12 + line.size(withAttributes: [.font: font]).width)
        }
    }

    func testEachNumberSaysWhichLimitIsBehindIt() {
        let limits = MenuBarLimits.shown(windows, chosen: ["Claude/", "highest"], remaining: false, now: now)
        XCTAssertEqual(limits.map(\.text), ["Claude 71%", "Codex 7d 100%"])
        XCTAssertEqual(limits.map(\.detail), ["Claude 5h 71% used", "Codex 7d 100% used"])
        XCTAssertEqual(shown(windows, ["Claude/", "Codex/plus"], remaining: true), ["Claude 29% left", "plus 5% left"])
        // The fullest of all is Codex's here, and one limit appears once.
        XCTAssertEqual(shown(windows, ["Codex/", "highest", "x7"]), ["Codex 100%"])
    }
}
