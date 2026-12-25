import AppKit
import NudgeCore

/// Finds and opens installed apps.
@MainActor
enum Apps {
    private static let folders = [
        "/Applications", "/System/Applications", "/System/Applications/Utilities", "/System/Cryptexes/App/System/Applications",
        NSHomeDirectory() + "/Applications",
    ]

    static let installed: [URL] = folders.flatMap { folder in
        let url = URL(filePath: folder)
        return (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
    }.filter { $0.pathExtension == "app" }

    static var names: [String] { installed.map(name) }

    static func name(_ url: URL) -> String { url.deletingPathExtension().lastPathComponent }

    static func find(_ name: String) throws -> URL {
        switch Matcher.find(name, in: names) {
        case .sure(let index): return installed[index]
        case .unsure(let indexes) where indexes.count == 1: return installed[indexes[0]]
        case .unsure: throw Failure("I can't find an app called \(name).")
        }
    }

    static func open(_ url: URL) async throws -> TargetApp {
        if let blocked = Safety.blockedApp(Bundle(url: url)?.bundleIdentifier) {
            throw Failure("Nudge never controls \(blocked), to keep you safe.")
        }
        let app = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        guard let target = TargetApp(app) else { throw Failure("\(name(url)) didn't open.") }
        return target
    }
}

extension Apps {
    private static let browsers: Set = [
        "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "com.microsoft.edgemac", "com.brave.Browser",
        "company.thebrowser.Browser",
    ]

    /// Searches in the browser you're already using, or your default one.
    static func searchWeb(for words: String, in app: TargetApp) async throws -> TargetApp {
        var search = URLComponents(string: "https://www.google.com/search")!
        search.queryItems = [URLQueryItem(name: "q", value: words)]
        let current = app.bundleID.flatMap { browsers.contains($0) ? NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) : nil }
        guard let page = search.url, let browser = current ?? NSWorkspace.shared.urlForApplication(toOpen: page) else {
            throw Failure("I can't find a web browser.")
        }
        let opened = try await NSWorkspace.shared.open([page], withApplicationAt: browser, configuration: .init())
        guard let target = TargetApp(opened) else { throw Failure("The browser didn't open.") }
        return target
    }
}
