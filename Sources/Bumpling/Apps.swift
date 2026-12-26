import AppKit
import BumplingCore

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
            throw Failure("Bumpling never controls \(blocked), to keep you safe.")
        }
        let app = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        guard let target = TargetApp(app) else { throw Failure("\(name(url)) didn't open.") }
        return target
    }
}

extension Apps {
    private static let webPage = URL(string: "https://example.com")!

    /// Every installed browser, as bundle ID and name.
    static var browsers: [(id: String, name: String)] {
        NSWorkspace.shared.urlsForApplications(toOpen: webPage)
            .compactMap { url in Bundle(url: url)?.bundleIdentifier.map { ($0, name(url)) } }
            .sorted { $0.1 < $1.1 }
    }

    static var defaultBrowser: String { NSWorkspace.shared.urlForApplication(toOpen: webPage).map(name) ?? "none" }

    static func isBrowser(_ app: TargetApp) -> Bool { browsers.contains { $0.id == app.bundleID } }

    /// Uses the browser with this bundle ID, or the Mac's default one if it's empty or no longer installed.
    static func openPage(_ page: URL, in browserID: String) async throws -> TargetApp {
        let chosen = NSWorkspace.shared.urlForApplication(withBundleIdentifier: browserID)
        guard let browser = chosen ?? NSWorkspace.shared.urlForApplication(toOpen: webPage) else {
            throw Failure("I can't find a web browser.")
        }
        let opened = try await NSWorkspace.shared.open([page], withApplicationAt: browser, configuration: .init())
        guard let target = TargetApp(opened) else { throw Failure("The browser didn't open.") }
        return target
    }
}
