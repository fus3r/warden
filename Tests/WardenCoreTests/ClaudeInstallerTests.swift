import XCTest
@testable import WardenCore

final class ClaudeInstallerTests: XCTestCase {
    private var folder: URL!
    private var settings: URL!
    private var helper: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        settings = folder.appendingPathComponent("settings.json")
        helper = try makeHelper("Warden.app")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testConnectingKeepsUserSettingsAndDisconnectRestoresThem() throws {
        let original: [String: Any] = [
            "model": "opus",
            "statusLine": ["type": "command", "command": "~/.claude/statusline.sh", "padding": 2],
            "hooks": ["Stop": [["matcher": "", "hooks": [["type": "command", "command": "afplay done.aiff"]]]]]
        ]
        try JSONSerialization.data(withJSONObject: original).write(to: settings)

        try ClaudeInstaller.install(helper: helper, settingsURL: settings)
        var root = try read()
        let line = try XCTUnwrap(root["statusLine"] as? [String: Any])
        let command = try XCTUnwrap(line["command"] as? String)
        XCTAssertTrue(command.contains("\"\(helper.path)\" claude-status --chain "))
        XCTAssertEqual(ClaudeInstaller.chainArgument(command).flatMap(ClaudeInstaller.chainedCommand), "~/.claude/statusline.sh")
        XCTAssertEqual(line["padding"] as? Int, 2)
        XCTAssertEqual(root["model"] as? String, "opus")
        XCTAssertEqual(stopCommands(root), ["afplay done.aiff", ClaudeInstaller.eventCommand(helper, "claude-event")])
        XCTAssertEqual(ClaudeInstaller.status(helper: helper, settingsURL: settings), .connected)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("settings.warden-backup.json").path))

        // Connecting again from a moved app repairs the paths without duplicating hooks or the chain.
        let moved = try makeHelper("Moved/Warden.app")
        XCTAssertEqual(ClaudeInstaller.status(helper: moved, settingsURL: settings), .needsRepair)
        try ClaudeInstaller.install(helper: moved, settingsURL: settings)
        root = try read()
        XCTAssertEqual(stopCommands(root), ["afplay done.aiff", ClaudeInstaller.eventCommand(moved, "claude-event")])
        XCTAssertEqual(((root["statusLine"] as? [String: Any])?["command"] as? String)?.components(separatedBy: "--chain").count, 2)
        XCTAssertEqual(ClaudeInstaller.status(helper: moved, settingsURL: settings), .connected)

        try ClaudeInstaller.uninstall(settingsURL: settings)
        root = try read()
        XCTAssertEqual(NSDictionary(dictionary: root["statusLine"] as? [String: Any] ?? [:]),
                       NSDictionary(dictionary: original["statusLine"] as! [String: Any]))
        XCTAssertEqual(stopCommands(root), ["afplay done.aiff"])
        XCTAssertEqual((root["hooks"] as? [String: Any])?.keys.sorted(), ["Stop"])
        XCTAssertEqual(ClaudeInstaller.status(helper: moved, settingsURL: settings), .notConnected)
    }

    func testEventsAreConnectedOnlyForAClaudeCodeThatKnowsThem() throws {
        XCTAssertEqual(ClaudeInstaller.hookEvents(forVersion: "2.1.281"), ClaudeInstaller.hookEvents)
        XCTAssertEqual(ClaudeInstaller.hookEvents(forVersion: "2.1.50"),
                       ["UserPromptSubmit", "PermissionRequest", "Notification", "Stop", "SessionEnd"])
        XCTAssertEqual(ClaudeInstaller.hookEvents(forVersion: nil), ["UserPromptSubmit", "Notification", "Stop", "SessionEnd"])

        // An older Claude Code skips a settings file naming an event it does not know, so such a hook needs a repair.
        try ClaudeInstaller.install(helper: helper, settingsURL: settings)
        let older = ClaudeInstaller.hookEvents(forVersion: "2.1.50")
        XCTAssertEqual(ClaudeInstaller.status(helper: helper, settingsURL: settings, events: older), .needsRepair)
        try ClaudeInstaller.install(helper: helper, settingsURL: settings, events: older)
        XCTAssertEqual(ClaudeInstaller.status(helper: helper, settingsURL: settings, events: older), .connected)
        XCTAssertNil((try read()["hooks"] as? [String: Any])?["StopFailure"])
    }

    func testInvalidSettingsAreLeftUntouched() throws {
        let broken = Data("{ \"model\": ".utf8)
        try broken.write(to: settings)
        XCTAssertThrowsError(try ClaudeInstaller.install(helper: helper, settingsURL: settings))
        XCTAssertEqual(try Data(contentsOf: settings), broken)
    }

    func testHookCommandsRunTheLiteralHelperPath() throws {
        let helper = try makeHelper("Warden's $WARDEN_TEST_PATH `printf changed` \"preview\" \\.app")
        try Data("#!/bin/sh\nprintf '%s\\n' \"$1\"\n".utf8).write(to: helper)
        try ClaudeInstaller.install(helper: helper, settingsURL: settings)
        let root = try read()
        let status = try XCTUnwrap((root["statusLine"] as? [String: Any])?["command"] as? String)
        let event = try XCTUnwrap(stopCommands(root).first)

        for (command, argument) in [(status, "claude-status"), (event, "claude-event")] {
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", command]
            process.environment = ["WARDEN_TEST_PATH": "expanded"]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
            XCTAssertEqual(String(decoding: data, as: UTF8.self), argument + "\n")
        }
        XCTAssertEqual(ClaudeInstaller.status(helper: helper, settingsURL: settings), .connected)
    }

    func testDeletingTheAppLeavesNoErrorsAndBringsBackTheStatusLine() throws {
        try Data("#!/bin/sh\necho \"bridge $1\"\n".utf8).write(to: helper)
        let own = "read input; echo \"mine $input\" # my line"
        try JSONSerialization.data(withJSONObject: ["statusLine": ["type": "command", "command": own]]).write(to: settings)
        try ClaudeInstaller.install(helper: helper, settingsURL: settings)
        let root = try read()
        let status = try XCTUnwrap((root["statusLine"] as? [String: Any])?["command"] as? String)
        let event = try XCTUnwrap(stopCommands(root).first)

        XCTAssertEqual(try run(status), "bridge claude-status\n")
        XCTAssertEqual(try run(event), "bridge claude-event\n")
        try FileManager.default.removeItem(at: folder.appendingPathComponent("Warden.app"))
        XCTAssertEqual(try run(status), "mine session\n")
        XCTAssertEqual(try run(event), "")

        // Without a status line of your own there is nothing to bring back, and still nothing to fail.
        XCTAssertEqual(try run(ClaudeInstaller.statusCommand(helper, "claude-status", chain: nil)), "")
    }

    func testTheCommandsOfEarlierVersionsCountAsConnected() throws {
        let bridge = "\"\(helper.path)\""
        let hook = [["hooks": [["type": "command", "command": "\(bridge) claude-event"]]]]
        let earlier: [String: Any] = ["statusLine": ["type": "command", "command": "\(bridge) claude-status"],
                                      "hooks": Dictionary(uniqueKeysWithValues: ClaudeInstaller.hookEvents.map { ($0, hook) })]
        try JSONSerialization.data(withJSONObject: earlier).write(to: settings)
        XCTAssertEqual(ClaudeInstaller.status(helper: helper, settingsURL: settings), .connected)
    }

    func testAnEmptySettingsFileCountsAsEmpty() throws {
        try Data("\n".utf8).write(to: settings)
        try ClaudeInstaller.install(helper: helper, settingsURL: settings)
        XCTAssertEqual(ClaudeInstaller.status(helper: helper, settingsURL: settings), .connected)
    }

    func testSettingsLinkedFromDotfilesStayLinkedAndPrivate() throws {
        let manager = FileManager.default
        let dotfiles = folder.appendingPathComponent("dotfiles", isDirectory: true)
        try manager.createDirectory(at: dotfiles, withIntermediateDirectories: true)
        let kept = dotfiles.appendingPathComponent("claude.json")
        let original = Data(#"{"env":{"TOKEN":"private"}}"#.utf8)
        try original.write(to: kept)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: kept.path)
        try manager.createSymbolicLink(at: settings, withDestinationURL: kept)

        try ClaudeInstaller.install(helper: helper, settingsURL: settings)
        XCTAssertEqual(try manager.destinationOfSymbolicLink(atPath: settings.path), kept.path)
        XCTAssertEqual(try manager.attributesOfItem(atPath: kept.path)[.posixPermissions] as? Int, 0o600)
        XCTAssertEqual(ClaudeInstaller.status(helper: helper, settingsURL: kept), .connected)
        // The backup is a copy of the original, not a second link to the file that changed.
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("settings.warden-backup.json")), original)
    }

    private func makeHelper(_ app: String) throws -> URL {
        let url = folder.appendingPathComponent("\(app)/Contents/Helpers/WardenBridge")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    /// What a command prints, errors included, when agents run it: through `sh`, with JSON on its input.
    private func run(_ command: String) throws -> String {
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = output
        try process.run()
        input.fileHandleForWriting.write(Data("session\n".utf8))
        try input.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, command)
        return String(decoding: data, as: UTF8.self)
    }

    private func read() throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: settings)) as? [String: Any])
    }

    private func stopCommands(_ root: [String: Any]) -> [String] {
        let groups = (root["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]] ?? []
        return groups.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
    }
}
