import Foundation

public enum Safety {
    /// Apps Bumpling never controls, because one wrong step in them is too costly.
    static let blockedApps: [String: String] = [
        "com.apple.systempreferences": "System Settings",
        "com.apple.keychainaccess": "Keychain Access",
        "com.apple.Passwords": "Passwords",
        "com.1password.1password": "1Password",
        "com.bitwarden.desktop": "Bitwarden",
        "org.keepassxc.keepassxc": "KeePassXC",
        "com.dashlane.Dashlane": "Dashlane",
        "com.lastpass.LastPass": "LastPass",
        "me.proton.pass.electron": "Proton Pass",
        "com.apple.Terminal": "Terminal",
        "com.googlecode.iterm2": "iTerm",
        "com.mitchellh.ghostty": "Ghostty",
        "dev.warp.Warp-Stable": "Warp",
        "net.kovidgoyal.kitty": "kitty",
        "com.github.wez.wezterm": "WezTerm",
        "org.alacritty": "Alacritty",
        "com.apple.Automator": "Automator",
        "com.apple.ScriptEditor2": "Script Editor",
        "com.apple.DiskUtility": "Disk Utility",
        "com.apple.MigrateAssistant": "Migration Assistant",
    ]

    static let riskyWords: Set = [
        "send", "reply", "post", "publish", "share", "tweet", "submit", "forward",
        "delete", "remove", "erase", "trash", "bin", "discard", "reset", "overwrite", "replace",
        "buy", "purchase", "pay", "order", "checkout", "subscribe", "unsubscribe", "book", "transfer", "bid", "donate",
        "confirm", "accept", "agree", "allow", "install", "uninstall",
        "quit", "close", "shutdown", "restart", "logout", "signout", "block",
    ]
    static let moneyWords: Set = [
        "buy", "purchase", "pay", "order", "checkout", "subscribe", "book", "transfer", "bid", "donate",
    ]
    static let riskyPhrases = ["log out", "sign out", "shut down", "check out", "don t save", "place order", "empty"]
    static let riskyShortcuts: Set = ["q", "w", "delete", "return"]

    public static func blockedApp(_ bundleID: String?) -> String? {
        bundleID.flatMap { blockedApps[$0] }
    }

    /// Why a person should approve this step first, or nil if it's easy to undo.
    /// `label` is the real name of the control, which can differ from what was asked for.
    public static func reasonToAsk(_ step: Step, label: String, afterSearch: Bool) -> String? {
        switch step.action {
        case .open, .search:
            return nil
        case .type:
            return looksSensitive(step.text) ? "This looks like a card number or password." : nil
        case .key:
            guard let press = KeyPress(step.target) else { return nil }
            if press.modifiers.contains(.command) && riskyShortcuts.contains(press.key) {
                return "\(press.name) can send, close or delete things."
            }
            return press.key == "return" && !afterSearch ? "Return can send or submit things." : nil
        case .click:
            return isRisky(label) || isRisky(step.target) ? "This might be hard to undo." : nil
        }
    }

    /// Spending money or typing something secret always needs a real click, even when voice answers are on.
    public static func needsClick(_ step: Step, label: String) -> Bool {
        let words = (label + " " + step.target).lowercased().split { !$0.isLetter }.map(String.init)
        let isMoney = !moneyWords.isDisjoint(with: words) || words.joined(separator: " ").contains("check out")
        return step.action == .type ? looksSensitive(step.text) : isMoney
    }

    static func isRisky(_ label: String) -> Bool {
        let words = label.lowercased().split { !$0.isLetter }.map(String.init)
        let text = " " + words.joined(separator: " ") + " "
        return !riskyWords.isDisjoint(with: words) || riskyPhrases.contains { text.contains(" \($0) ") }
    }

    static func looksSensitive(_ text: String) -> Bool {
        let digits = text.filter { $0.isNumber || $0 == " " || $0 == "-" }
        let isCard = digits.count == text.count && (13...19).contains(text.filter(\.isNumber).count)
        return isCard || text.lowercased().contains("password")
    }

    public static func isSearch(_ label: String) -> Bool {
        let words = Set(label.lowercased().split { !$0.isLetter }.map(String.init))
        return !words.isDisjoint(with: ["search", "address", "find", "url"])
    }
}
