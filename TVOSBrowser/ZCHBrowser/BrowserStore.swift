import Foundation
import SwiftUI
import WebKit

struct BookmarkItem: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var url: String

    init(id: UUID = UUID(), title: String, url: String) {
        self.id = id
        self.title = title
        self.url = url
    }
}

enum BrowserError: Identifiable {
    var id: String { message }
    case load(String)
    var message: String {
        switch self {
        case .load(let s): return s
        }
    }
}

final class BrowserStore: ObservableObject {
    @Published var addressText = ""
    @Published var pageTitle = "ZCH Browser"
    @Published var currentURLString = ""
    @Published var isLoading = false
    @Published var progress: Double = 0
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var loadError: BrowserError?
    @Published var desktopMode = true
    @Published var bookmarks: [BookmarkItem] = []
    @Published var history: [BookmarkItem] = []
    @Published var lastLoadedURL: URL?

    // Incremented to ask TVWebView to perform a navigation / reload / UA change
    @Published var navigateToken: Int = 0
    @Published var navigateURL: URL?
    @Published var reloadToken: Int = 0
    @Published var uaToken: Int = 0
    @Published var goBackToken: Int = 0
    @Published var goForwardToken: Int = 0

    private let bookmarksKey = "zchbrowser.bookmarks.v1"
    private let historyKey = "zchbrowser.history.v1"
    private let modeKey = "zchbrowser.desktopmode.v1"

    static let defaultBookmarks: [BookmarkItem] = [
        BookmarkItem(title: "百度", url: "https://www.baidu.com"),
        BookmarkItem(title: "哔哩哔哩", url: "https://www.bilibili.com"),
        BookmarkItem(title: "Bing 搜索", url: "https://cn.bing.com"),
        BookmarkItem(title: "维基百科", url: "https://zh.wikipedia.org"),
        BookmarkItem(title: "音乐服务", url: "http://192.168.50.63:8765/"),
        BookmarkItem(title: "GitHub", url: "https://github.com")
    ]

    static let desktopUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"
    static let mobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1"

    init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: bookmarksKey),
           let saved = try? JSONDecoder().decode([BookmarkItem].self, from: data) {
            bookmarks = saved
        } else {
            bookmarks = Self.defaultBookmarks
        }
        if let data = defaults.data(forKey: historyKey),
           let saved = try? JSONDecoder().decode([BookmarkItem].self, from: data) {
            history = saved
        }
        desktopMode = defaults.object(forKey: modeKey) as? Bool ?? true
    }

    func saveBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            UserDefaults.standard.set(data, forKey: bookmarksKey)
        }
    }

    func saveHistory() {
        if let data = try? JSONEncoder().encode(Array(history.prefix(24))) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    func toggleMode() {
        desktopMode.toggle()
        UserDefaults.standard.set(desktopMode, forKey: modeKey)
        uaToken += 1
    }

    static func normalize(_ raw: String) -> URL? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        let isLocal = s.hasPrefix("192.168.") || s.hasPrefix("10.") ||
                      s.hasPrefix("127.") || s.hasPrefix("localhost") ||
                      s.hasPrefix("http://192.168.") || s.hasPrefix("http://10.") ||
                      s.hasPrefix("http://127.") || s.hasPrefix("http://localhost")
        let looksLikeDomain = s.contains(".") && !s.contains(" ")
        if !looksLikeDomain {
            let q = s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s
            return URL(string: "https://cn.bing.com/search?q=" + q)
        }
        let scheme = s.hasPrefix("http://") || s.hasPrefix("https://") ? "" : (isLocal ? "http://" : "https://")
        return URL(string: scheme + s)
    }

    func open(_ raw: String) {
        guard let url = Self.normalize(raw) else { return }
        load(url)
    }

    func load(_ url: URL) {
        loadError = nil
        lastLoadedURL = url
        navigateURL = url
        navigateToken += 1
        addressText = url.absoluteString
    }

    func reload() {
        loadError = nil
        reloadToken += 1
    }

    func goBack() {
        loadError = nil
        goBackToken += 1
    }

    func goForward() {
        loadError = nil
        goForwardToken += 1
    }

    func reloadAsHTTP() {
        guard var comps = URLComponents(url: lastLoadedURL ?? URL(string: addressText), resolvingAgainstBaseURL: false),
              comps.scheme != nil else { return }
        comps.scheme = "http"
        if let url = comps.url { load(url) }
    }

    func addBookmark(title: String, url: String) {
        let clean = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if bookmarks.contains(where: { $0.url == clean }) { return }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? clean : title
        bookmarks.append(BookmarkItem(title: String(name.prefix(28)), url: clean))
        saveBookmarks()
    }

    func removeBookmark(_ item: BookmarkItem) {
        bookmarks.removeAll { $0.id == item.id }
        saveBookmarks()
    }

    func recordHistory(title: String, url: String) {
        guard url.hasPrefix("http") else { return }
        if history.first?.url == url { return }
        history.removeAll { $0.url == url }
        history.insert(BookmarkItem(title: String(title.prefix(36)), url: url), at: 0)
        saveHistory()
    }

    func clearHistory() {
        history.removeAll()
        saveHistory()
    }
}
