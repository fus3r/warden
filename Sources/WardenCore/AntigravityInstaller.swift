import Foundation

/// Adds or removes Warden's status line in Antigravity's CLI settings, and Warden's hooks in the hook file that the CLI
/// and the Antigravity app share. Everything else in both files stays, and each is backed up before every change.
public enum AntigravityInstaller {
    public static let hookEvents = ["SessionStart", "PreInvocation", "Stop"]
    /// hooks.json names each set of hooks; Warden's set has this name.
    static let hookName = "warden"

    public static var defaultSettingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/antigravity-cli/settings.json")
    }

    public static var defaultHooksURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/config/hooks.json")
    }

    /// Connected when the status line and each of `hookEvents` run the bridge at `helper`.
    public static func status(helper: URL, settingsURL: URL = defaultSettingsURL, hooksURL: URL = defaultHooksURL) -> ClaudeConnection {
        let settings = (try? read(settingsURL)).flatMap { $0 }
        let hooks = (try? read(hooksURL)).flatMap { $0 }
        let statusCommand = (settings?["statusLine"] as? [String: Any])?["command"] as? String
        let ownsStatus = statusCommand.map(isWardenStatus) ?? false
        let mine = hooks?[hookName] as? [String: Any]
        if !ownsStatus && mine == nil { return .notConnected }
        let bridge = ClaudeInstaller.quoted(helper)
        let current = ownsStatus && statusCommand?.contains("\(bridge) agy-status") == true
            && Set((mine ?? [:]).keys) == Set(hookEvents)
            && hookEvents.allSatisfy { event in
                let commands = commands(in: mine?[event])
                return commands.count == 1 && commands[0].contains("\(bridge) agy-event")
            }
        return current ? .connected : .needsRepair
    }

    /// Connects or repairs Warden. A status line of your own keeps running: the bridge runs it and prints its output.
    public static func install(helper: URL, settingsURL: URL = defaultSettingsURL, hooksURL: URL = defaultHooksURL) throws {
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { throw InstallError.missingHelper }
        // Both files are read first, so one that is not valid JSON leaves the other unchanged too.
        var settings = try read(settingsURL) ?? [:]
        var hooks = try read(hooksURL) ?? [:]

        var line = settings["statusLine"] as? [String: Any] ?? [:]
        var chain: String?
        if let existing = line["command"] as? String {
            chain = isWardenStatus(existing) ? ClaudeInstaller.chainArgument(existing)
                : (try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]))?.base64EncodedString()
        } else {
            // Without a status line of your own, Antigravity's built-in one stays, with Warden's line below it.
            line["stack_with_default"] = true
        }
        line["type"] = "command"
        line["command"] = ClaudeInstaller.statusCommand(helper, "agy-status", chain: chain)
        settings["statusLine"] = line

        hooks[hookName] = Dictionary(uniqueKeysWithValues: hookEvents.map { event in
            (event, [["type": "command", "command": ClaudeInstaller.eventCommand(helper, "agy-event"), "timeout": 10]])
        })
        try write(settings, to: settingsURL)
        try write(hooks, to: hooksURL)
    }

    /// Removes Warden's hooks and restores the status line that was in place before connecting.
    public static func uninstall(settingsURL: URL = defaultSettingsURL, hooksURL: URL = defaultHooksURL) throws {
        if var settings = try read(settingsURL), let line = settings["statusLine"] as? [String: Any],
           let command = line["command"] as? String, isWardenStatus(command) {
            if let chain = ClaudeInstaller.chainArgument(command), let data = Data(base64Encoded: chain),
               let original = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                settings["statusLine"] = original
            } else {
                settings.removeValue(forKey: "statusLine")
            }
            try write(settings, to: settingsURL)
        }
        if var hooks = try read(hooksURL), hooks[hookName] != nil {
            hooks.removeValue(forKey: hookName)
            try write(hooks, to: hooksURL)
        }
    }

    private static func isWardenStatus(_ command: String) -> Bool {
        command.contains("WardenBridge") && command.contains(" agy-status")
    }

    private static func commands(in handlers: Any?) -> [String] {
        (handlers as? [[String: Any]] ?? []).compactMap { $0["command"] as? String }
    }

    /// Nil when the file does not exist. An empty file, as Antigravity leaves some, counts as an empty object.
    private static func read(_ url: URL) throws -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if data.allSatisfy({ $0 == 32 || $0 == 10 || $0 == 13 || $0 == 9 }) { return [:] }
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw InstallError.invalidFile(url.lastPathComponent)
        }
        return root
    }

    private static func write(_ root: [String: Any], to url: URL) throws {
        let manager = FileManager.default
        let folder = url.deletingLastPathComponent()
        // A linked file, as with dotfiles, is copied and changed where it is, so the link stays.
        let file = url.resolvingSymlinksInPath()
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let stem = url.deletingPathExtension().lastPathComponent
        // Antigravity keeps its settings readable only by you; a replaced file keeps the original's permissions.
        var permissions = 0o600
        if manager.fileExists(atPath: file.path) {
            permissions = (try? manager.attributesOfItem(atPath: file.path))?[.posixPermissions] as? Int ?? 0o600
            let original = folder.appendingPathComponent("\(stem).warden-backup.json")
            if !manager.fileExists(atPath: original.path) { try manager.copyItem(at: file, to: original) }
            let previous = folder.appendingPathComponent("\(stem).warden-previous.json")
            try? manager.removeItem(at: previous)
            try manager.copyItem(at: file, to: previous)
        }
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: file, options: .atomic)
        try? manager.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
    }

    private enum InstallError: LocalizedError {
        case missingHelper
        case invalidFile(String)

        var errorDescription: String? {
            switch self {
            case .missingHelper: return "The Warden bridge is missing from the app bundle."
            case .invalidFile(let name): return "Antigravity's \(name) is not valid JSON, so Warden left its files unchanged."
            }
        }
    }
}
