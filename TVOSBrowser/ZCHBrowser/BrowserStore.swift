import Foundation
import SwiftUI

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

struct PageBlock: Identifiable, Codable, Hashable {
    enum Kind: String, Codable, Hashable {
        case heading
        case paragraph
        case link
        case image
        case video
        case info
    }
    let id: String
    var kind: Kind
    var text: String
    var url: String

    init(kind: Kind, text: String, url: String = "") {
        self.id = UUID().uuidString
        self.kind = kind
        self.text = text
        self.url = url
    }
}

struct PageData: Codable {
    var title: String = ""
    var blocks: [PageBlock] = []
    var sourceURL: String = ""
}

struct ProxyPageResponse: Codable {
    var title: String
    var blocks: [ProxyBlock]
    struct ProxyBlock: Codable {
        var kind: String
        var text: String
        var url: String?
    }
}

final class BrowserStore: ObservableObject {
    @Published var addressText = ""
    @Published var pageTitle = "ZCH Browser"
    @Published var currentURLString = ""
    @Published var page = PageData()
    @Published var isLoading = false
    @Published var loadError: String?
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var desktopMode = true
    @Published var useProxy = false
    @Published var proxyBase = "http://192.168.50.63:8899"
    @Published var bookmarks: [BookmarkItem] = []
    @Published var history: [BookmarkItem] = []

    private var backStack: [String] = []
    private var forwardStack: [String] = []
    private let bookmarksKey = "zchbrowser.bookmarks.v1"
    private let historyKey = "zchbrowser.history.v1"
    private let modeKey = "zchbrowser.desktopmode.v1"
    private let proxyKey = "zchbrowser.proxy.v1"
    private let proxyBaseKey = "zchbrowser.proxybase.v1"

    static let desktopUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"
    static let mobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1"

    static let defaultBookmarks: [BookmarkItem] = [
        BookmarkItem(title: "Bing 搜索", url: "https://cn.bing.com"),
        BookmarkItem(title: "维基百科", url: "https://zh.wikipedia.org"),
        BookmarkItem(title: "百度", url: "https://www.baidu.com"),
        BookmarkItem(title: "哔哩哔哩", url: "https://www.bilibili.com"),
        BookmarkItem(title: "音乐服务", url: "http://192.168.50.63:8765/"),
        BookmarkItem(title: "GitHub", url: "https://github.com")
    ]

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
        useProxy = defaults.object(forKey: proxyKey) as? Bool ?? false
        proxyBase = defaults.string(forKey: proxyBaseKey) ?? "http://192.168.50.63:8899"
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
    }

    func setProxy(_ enabled: Bool) {
        useProxy = enabled
        UserDefaults.standard.set(enabled, forKey: proxyKey)
    }

    func setProxyBase(_ value: String) {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/$", with: "", options: .regularExpression)
        guard !clean.isEmpty else { return }
        proxyBase = clean
        UserDefaults.standard.set(clean, forKey: proxyBaseKey)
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

    func open(_ raw: String, pushingHistory: Bool = true) {
        guard let url = Self.normalize(raw) else { return }
        load(url, pushingHistory: pushingHistory)
    }

    func goBack() {
        guard !backStack.isEmpty else { return }
        let previous = backStack.removeLast()
        if !currentURLString.isEmpty { forwardStack.append(currentURLString) }
        updateNavFlags()
        if let url = URL(string: previous) { load(url, pushingHistory: false) }
    }

    func goForward() {
        guard !forwardStack.isEmpty else { return }
        let next = forwardStack.removeLast()
        if !currentURLString.isEmpty { backStack.append(currentURLString) }
        updateNavFlags()
        if let url = URL(string: next) { load(url, pushingHistory: false) }
    }

    func reload() {
        guard let url = URL(string: currentURLString) else { return }
        load(url, pushingHistory: false)
    }

    private func updateNavFlags() {
        canGoBack = !backStack.isEmpty
        canGoForward = !forwardStack.isEmpty
    }

    func load(_ url: URL, pushingHistory: Bool) {
        if pushingHistory, !currentURLString.isEmpty, currentURLString != url.absoluteString {
            backStack.append(currentURLString)
            forwardStack.removeAll()
            updateNavFlags()
        }
        addressText = url.absoluteString
        currentURLString = url.absoluteString
        pageTitle = url.host ?? url.absoluteString
        isLoading = true
        loadError = nil
        page = PageData(title: pageTitle, blocks: [PageBlock(kind: .info, text: "正在打开 \(url.absoluteString)")], sourceURL: url.absoluteString)

        if useProxy {
            loadViaProxy(url)
        } else {
            loadDirect(url)
        }
    }

    private func loadDirect(_ url: URL) {
        var req = URLRequest(url: url)
        req.setValue(desktopMode ? Self.desktopUA : Self.mobileUA, forHTTPHeaderField: "User-Agent")
        req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        req.setValue("zh-CN,zh;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        req.timeoutInterval = 20
        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.isLoading = false
                if let error = error {
                    self.loadError = error.localizedDescription
                    self.page = PageData(title: self.pageTitle, blocks: [], sourceURL: url.absoluteString)
                    return
                }
                guard let data = data else {
                    self.loadError = "没有收到网页内容"
                    return
                }
                let html = Self.decodeHTML(data)
                let finalURL = (response as? HTTPURLResponse)?.url ?? url
                let parsed = SimpleHTMLParser.parse(html, base: finalURL)
                self.applyPage(title: parsed.title.isEmpty ? (finalURL.host ?? "网页") : parsed.title,
                               blocks: parsed.blocks,
                               url: finalURL.absoluteString)
            }
        }.resume()
    }

    private func loadViaProxy(_ url: URL) {
        let encoded = url.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? url.absoluteString
        guard let pURL = URL(string: proxyBase + "/fetch?url=" + encoded) else {
            isLoading = false
            loadError = "代理地址无效"
            return
        }
        var req = URLRequest(url: pURL)
        req.timeoutInterval = 25
        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.isLoading = false
                if let error = error {
                    self.loadError = "解析代理连接失败：\(error.localizedDescription)"
                    return
                }
                guard let data = data,
                      let resp = try? JSONDecoder().decode(ProxyPageResponse.self, from: data) else {
                    self.loadError = "解析代理返回格式无效，请确认电脑端 browser_server.py 正在运行"
                    return
                }
                var blocks: [PageBlock] = []
                for b in resp.blocks {
                    let kind = PageBlock.Kind(rawValue: b.kind) ?? .paragraph
                    blocks.append(PageBlock(kind: kind, text: b.text, url: b.url ?? ""))
                }
                self.applyPage(title: resp.title.isEmpty ? (url.host ?? "网页") : resp.title,
                               blocks: blocks,
                               url: url.absoluteString)
            }
        }.resume()
    }

    private func applyPage(title: String, blocks: [PageBlock], url: String) {
        pageTitle = title
        addressText = url
        currentURLString = url
        page = PageData(title: title, blocks: blocks, sourceURL: url)
        recordHistory(title: title, url: url)
    }

    static func decodeHTML(_ data: Data) -> String {
        if let s = String(data: data, encoding: .utf8) { return s }
        if let s = String(data: data, encoding: .gb18030) { return s }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }
}
