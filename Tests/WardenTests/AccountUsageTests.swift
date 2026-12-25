import WardenCore
import XCTest
@testable import Warden

final class AccountUsageTests: XCTestCase {
    private var home: URL!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: home)
    }

    /// npm installs `codex` as a script for `env node`, and an app opened from Finder has neither on its PATH.
    func testAProgramInstalledWithNvmIsFoundAndCanStartNode() throws {
        for version in ["v9.11.2", "v22.4.0"] {
            try script("#!/bin/sh\necho \"node of \(version)\"\n", at: ".nvm/versions/node/\(version)/bin/node")
            try script("#!/usr/bin/env node\n", at: ".nvm/versions/node/\(version)/bin/warden-test-cli")
        }
        let program = try XCTUnwrap(AccountUsage.executable("warden-test-cli", home: home))
        XCTAssertEqual(program.path, home.appendingPathComponent(".nvm/versions/node/v22.4.0/bin/warden-test-cli").path)

        let account = AgentAccount(provider: .codex, folder: home.appendingPathComponent(".codex"), name: nil)
        let environment = AccountUsage.environment(for: account, running: program, inherited: ["PATH": "/usr/bin:/bin"])
        let output = AccountUsage.output(of: program, arguments: [], environment: environment, timeout: 5)
        XCTAssertEqual(output.map { String(decoding: $0, as: UTF8.self) }, "node of v22.4.0\n")
    }

    func testAProgramThatNeverAnswersIsGivenUp() throws {
        let program = try script("#!/bin/sh\nexec sleep 30\n", at: "slow")
        let start = Date()
        XCTAssertNil(AccountUsage.output(of: program, arguments: ["--version"], environment: [:], timeout: 0.3))
        // Nor does one that ends but leaves its output open in a process it started.
        let parent = try script("#!/bin/sh\nsleep 4 &\necho 1.2.3\n", at: "parent")
        XCTAssertNil(AccountUsage.output(of: parent, arguments: [], environment: ["PATH": "/bin"], timeout: 2))
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
    }

    @discardableResult
    private func script(_ text: String, at path: String) throws -> URL {
        let file = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        return file
    }
}
