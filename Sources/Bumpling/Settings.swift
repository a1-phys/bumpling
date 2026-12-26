import Foundation
import BumplingCore
import Observation
import ServiceManagement

enum SearchEngine: String, CaseIterable, Identifiable {
    case google = "Google", duckDuckGo = "DuckDuckGo", bing = "Bing", ecosia = "Ecosia", brave = "Brave Search"

    var id: Self { self }

    func url(for words: String) -> URL {
        let address =
            switch self {
            case .google: "https://www.google.com/search"
            case .duckDuckGo: "https://duckduckgo.com/"
            case .bing: "https://www.bing.com/search"
            case .ecosia: "https://www.ecosia.org/search"
            case .brave: "https://search.brave.com/search"
            }
        return URL(string: address)!.appending(queryItems: [URLQueryItem(name: "q", value: words)])
    }
}

enum PanelPlace: String, CaseIterable, Identifiable {
    case bottom = "Bottom of the screen", top = "Top of the screen"
    var id: Self { self }
}

/// Everything the person can change. Saved as soon as it changes.
@MainActor @Observable
final class Settings {
    private static let store = UserDefaults.standard

    var talkKey: TalkKey { didSet { Self.store.set(try? JSONEncoder().encode(talkKey), forKey: "talkKey") } }
    var showsPlanFirst: Bool { didSet { Self.store.set(showsPlanFirst, forKey: "showsPlanFirst") } }
    var asksEveryStep: Bool { didSet { Self.store.set(asksEveryStep, forKey: "asksEveryStep") } }
    var takesSpokenAnswers: Bool { didSet { Self.store.set(takesSpokenAnswers, forKey: "takesSpokenAnswers") } }
    var saysAnswers: Bool { didSet { Self.store.set(saysAnswers, forKey: "saysAnswers") } }
    /// Leaves the character on screen between requests, until it's turned off.
    var staysOpen: Bool { didSet { Self.store.set(staysOpen, forKey: "staysOpen") } }
    var hidesCharacter: Bool { didSet { Self.store.set(hidesCharacter, forKey: "hidesCharacter") } }
    /// A browser's bundle ID, or empty for the Mac's default.
    var browser: String { didSet { Self.store.set(browser, forKey: "browser") } }
    var searchEngine: SearchEngine { didSet { Self.store.set(searchEngine.rawValue, forKey: "searchEngine") } }
    var place: PanelPlace { didSet { Self.store.set(place.rawValue, forKey: "place") } }

    init() {
        let store = Self.store
        talkKey = store.data(forKey: "talkKey").flatMap { try? JSONDecoder().decode(TalkKey.self, from: $0) } ?? .standard
        showsPlanFirst = store.bool(forKey: "showsPlanFirst")
        asksEveryStep = store.bool(forKey: "asksEveryStep")
        takesSpokenAnswers = store.bool(forKey: "takesSpokenAnswers")
        saysAnswers = store.bool(forKey: "saysAnswers")
        staysOpen = store.bool(forKey: "staysOpen")
        hidesCharacter = store.bool(forKey: "hidesCharacter")
        browser = store.string(forKey: "browser") ?? ""
        searchEngine = store.string(forKey: "searchEngine").flatMap(SearchEngine.init) ?? .google
        place = store.string(forKey: "place").flatMap(PanelPlace.init) ?? .bottom
    }

    static var opensAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    static func setOpensAtLogin(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
