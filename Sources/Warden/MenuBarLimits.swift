import AppKit
import WardenCore

/// The limits next to the menu bar icon: a subscription's fullest limit, or one limit by itself.
enum MenuBarLimits {
    struct Choice: Identifiable {
        let id: String
        let name: String
        /// The limit to show. Nil when nothing was reported in the last half hour.
        let window: UsageWindow?
        /// Its name in the menu bar, the same as in the menu's Usage section.
        let label: String
    }

    struct Shown {
        /// Nil for the only limit chosen, which needs no name.
        let name: String?
        let value: String
        /// The limit behind the number, for the tooltip and VoiceOver.
        let detail: String
        var text: String { [name, value].compactMap { $0 }.joined(separator: " ") }
    }

    static func subscriptions(_ windows: [UsageWindow], now: Date = Date()) -> [Choice] {
        var choices: [Choice] = []
        for window in windows where !choices.contains(where: { $0.id == subscription(window) }) {
            let own = windows.filter { subscription($0) == subscription(window) }
            // The menu calls a limit on one model by the model's name, so it counts only where every limit is one.
            let shared = own.filter { $0.scope == nil }
            let fullest = fullest(shared.isEmpty ? own : shared, now: now)
            choices.append(Choice(id: subscription(window), name: window.provider.rawValue + (window.account.map { " (\($0))" } ?? ""),
                                  window: fullest, label: fullest?.rowName ?? ""))
        }
        return choices
    }

    static func singles(_ windows: [UsageWindow], now: Date = Date()) -> [Choice] {
        let top = fullest(windows, now: now)
        return [Choice(id: "highest", name: "The fullest of all", window: top, label: top?.rowLabel ?? "")]
            + windows.map { Choice(id: $0.id, name: $0.name, window: $0.isCurrent(now: now) ? $0 : nil, label: $0.rowLabel) }
    }

    /// The ids chosen in Settings, and until then the main Claude and Codex subscriptions.
    static func chosen(_ windows: [UsageWindow], defaults: UserDefaults = .standard) -> [String] {
        if let ids = defaults.stringArray(forKey: "menuBarLimits") { return ids }
        // Up to build 15 there was one limit: the fullest, unless another was chosen.
        if let earlier = defaults.string(forKey: "menuBarWindow"), earlier != "highest" { return [earlier] }
        return [AgentProvider.claude, .codex].compactMap { provider in
            let own = windows.filter { $0.provider == provider }
            return (own.first { $0.account == nil } ?? own.first).map(subscription)
        }
    }

    /// "Claude 71%" for each chosen limit, or "71%" when only one is chosen.
    static func shown(_ windows: [UsageWindow], chosen: [String], remaining: Bool, now: Date = Date()) -> [Shown] {
        var seen = Set<String>()
        return (subscriptions(windows, now: now) + singles(windows, now: now)).compactMap { choice in
            // Two choices can lead to one limit, which appears once.
            guard chosen.contains(choice.id), let window = choice.window, seen.insert(window.id).inserted else { return nil }
            let used = Int(window.usedPercent.rounded())
            let value = remaining ? "\(max(0, 100 - used))% left" : "\(used)%"
            return Shown(name: chosen.count > 1 ? choice.label : nil, value: value,
                         detail: "\(window.name) \(value)\(remaining ? "" : " used")")
        }
    }

    /// How tall two rows can be: as tall as the notch, beside which the bar has less width and more height. Nil when a
    /// screen has no notch, since the item looks the same in every menu bar.
    @MainActor static var room: CGFloat? {
        let notches = NSScreen.screens.map(\.safeAreaInsets.top)
        return notches.contains(0) ? nil : notches.min()
    }

    /// The lantern, the count, and the limits in two rows, as one picture because a button's title has one line. The
    /// rows are as large as the count where they fit, and macOS hides an item that is too wide for the bar.
    static func picture(_ lantern: NSImage, count: String?, limits: [Shown], font: NSFont, room: CGFloat) -> NSImage {
        let rowFont = NSFont.monospacedDigitSystemFont(ofSize: min(font.pointSize, room * 0.36), weight: .medium)
        let step = rowFont.pointSize * 1.2
        let height = ceil(step + rowFont.capHeight - 2 * rowFont.descender)
        var placed: [(text: NSAttributedString, point: NSPoint)] = []
        /// Centers a text on the lantern, or as far above or below it as asked.
        func place(_ string: String, _ font: NSFont, x: CGFloat, above: CGFloat = 0) {
            placed.append((NSAttributedString(string: string, attributes: [.font: font]),
                           NSPoint(x: x, y: (height - font.capHeight) / 2 + font.descender + above)))
        }
        func width(_ string: String, _ font: NSFont) -> CGFloat { (string as NSString).size(withAttributes: [.font: font]).width }
        var end = lantern.size.width
        if let count {
            place(count, font, x: end + 4)
            end += 4 + width(count, font)
        }
        for start in stride(from: 0, to: limits.count, by: 2) {
            let rows = limits[start..<min(start + 2, limits.count)]
            let left = end + (start == 0 ? 8 : 12)
            end = left + (rows.map { width($0.name ?? "", rowFont) }.max() ?? 0) + 5 + (rows.map { width($0.value, rowFont) }.max() ?? 0)
            for (row, above) in zip(rows, rows.count == 1 ? [0] : [step / 2, -step / 2]) {
                place(row.name ?? "", rowFont, x: left, above: above)
                place(row.value, rowFont, x: end - width(row.value, rowFont), above: above)
            }
        }
        let image = NSImage(size: NSSize(width: ceil(end), height: height), flipped: false) { _ in
            lantern.draw(in: NSRect(origin: NSPoint(x: 0, y: (height - lantern.size.height) / 2), size: lantern.size))
            for (text, point) in placed { text.draw(at: point) }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func subscription(_ window: UsageWindow) -> String {
        "\(window.provider.rawValue)/\(window.account ?? "")"
    }

    private static func fullest(_ windows: [UsageWindow], now: Date) -> UsageWindow? {
        windows.filter { $0.isCurrent(now: now) }.max { $0.usedPercent < $1.usedPercent }
    }
}
