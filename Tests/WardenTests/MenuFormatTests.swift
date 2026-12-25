import XCTest
@testable import Warden

final class MenuFormatTests: XCTestCase {
    func testModelNamesReadAsTheProvidersWriteThem() {
        XCTAssertEqual(MenuFormat.modelName("claude-opus-5-6"), "Opus 5.6")
        XCTAssertEqual(MenuFormat.modelName("claude-haiku-4-5-20251001"), "Haiku 4.5")
        XCTAssertEqual(MenuFormat.modelName("claude-opus-5-6[1m][fast]"), "Opus 5.6 (Fast)")
        XCTAssertEqual(MenuFormat.modelName("gpt-6.3-astra"), "GPT-6.3 Astra")
        XCTAssertEqual(MenuFormat.modelName("gpt-6.2-sol[fast]"), "GPT-6.2 Sol (Fast)")
        // Names Warden does not know stay as they were reported.
        XCTAssertEqual(MenuFormat.modelName("codex-auto-review"), "codex-auto-review")
        XCTAssertEqual(MenuFormat.modelName("gemini-4-neon-high"), "gemini-4-neon-high")
        XCTAssertEqual(MenuFormat.modelName("unknown"), "unknown")
    }
}
