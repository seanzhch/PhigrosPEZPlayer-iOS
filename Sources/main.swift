// PhigrosPEZPlayer · iOS 壳
// 用内置 HTTP 服务把 Bundle 里的 www/ 目录以 http://127.0.0.1:<port>/ 提供，
// 这样 fetch / localStorage / WebAudio / <video> 的 Range 全部正常工作。
// （file:// 下 fetch 会被拦；自定义 scheme 下 localStorage 是 opaque origin 会失效，
//   所以必须用固定端口的本地 HTTP 服务，端口固定才能让 localStorage 的 origin 稳定。）

import UIKit
import WebKit
import AVFoundation
import Network

// MARK: - 入口

UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil,
                  NSStringFromClass(AppDelegate.self))

// MARK: - AppDelegate

final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        application.isIdleTimerDisabled = true

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setPreferredIOBufferDuration(0.005)
        try? session.setActive(true)

        let win = UIWindow(frame: UIScreen.main.bounds)
        win.backgroundColor = .black
        win.rootViewController = GameViewController()
        win.makeKeyAndVisible()
        window = win
        return true
    }
}

// MARK: - 游戏视图

final class GameViewController: UIViewController {
    private var web: WKWebView!
    private var server: LocalServer!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.suppressesIncrementalRendering = false
        if #available(iOS 14.0, *) {
            cfg.defaultWebpagePreferences.allowsContentJavaScript = true
        }

        web = WKWebView(frame: view.bounds, configuration: cfg)
        web.backgroundColor = .black
        web.isOpaque = false
        web.allowsBackForwardNavigationGestures = false
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.pinchGestureRecognizer?.isEnabled = false
        if #available(iOS 16.4, *) { web.isInspectable = true }
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        NSLayoutConstraint.activate([
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            web.topAnchor.constraint(equalTo: view.topAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let www = Bundle.main.bundleURL.appendingPathComponent("www", isDirectory: true)
        server = LocalServer(root: www)
        server.start(port: 47821) { [weak self] port in
            guard let self = self else { return }
            DispatchQueue.main.async {
                guard let url = URL(string: "http://127.0.0.1:\(port)/index.html") else { return }
                self.web.load(URLRequest(url: url))
            }
        }
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { [.landscapeLeft, .landscapeRight] }
    override var shouldAutorotate: Bool { false }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        web.frame = view.bounds
    }
}

// MARK: - 极简本地 HTTP 服务（支持 Range，供视频拖动）

final class LocalServer {
    private let root: URL
    private let queue = DispatchQueue(label: "pez.http", qos: .userInitiated)
    private var listener: NWListener?

    init(root: URL) { self.root = root }

    func start(port: UInt16, completion: @escaping (UInt16) -> Void) {
        var candidates: [UInt16] = []
        for i in 0..<6 { candidates.append(port &+ UInt16(i)) }
        tryListen(candidates: candidates, index: 0, completion: completion)
    }

    private func tryListen(candidates: [UInt16], index: Int, completion: @escaping (UInt16) -> Void) {
        guard index < candidates.count else {
            NSLog("[PEZ] no free port")
            return
        }
        let p = candidates[index]
        guard let nwPort = NWEndpoint.Port(rawValue: p) else {
            tryListen(candidates: candidates, index: index + 1, completion: completion)
            return
        }

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        // 只绑回环地址，避免系统弹出「本地网络」权限提示
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: nwPort)

        do {
            let l = try NWListener(using: params)
            var settled = false
            l.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    if settled { return }
                    settled = true
                    let actual = l.port?.rawValue ?? p
                    NSLog("[PEZ] listening on 127.0.0.1:\(actual)")
                    completion(actual)
                case .failed(let err):
                    if settled { return }
                    settled = true
                    NSLog("[PEZ] listen failed \(err)")
                    l.cancel()
                    self?.tryListen(candidates: candidates, index: index + 1, completion: completion)
                default:
                    break
                }
            }
            l.newConnectionHandler = { [weak self] conn in
                self?.handle(conn)
            }
            listener = l
            l.start(queue: queue)
        } catch {
            tryListen(candidates: candidates, index: index + 1, completion: completion)
        }
    }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: queue)
        readHead(conn, buffer: Data())
    }

    private func readHead(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, isComplete, error in
            guard let self = self else { conn.cancel(); return }
            var buf = buffer
            if let d = data { buf.append(d) }
            if let r = buf.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buf[..<r.lowerBound], as: UTF8.self)
                self.respond(conn, head: head)
                return
            }
            if error != nil || isComplete || buf.count > 65536 {
                conn.cancel()
                return
            }
            self.readHead(conn, buffer: buf)
        }
    }

    private func respond(_ conn: NWConnection, head: String) {
        let lines = head.components(separatedBy: "\r\n")
        guard let first = lines.first else { conn.cancel(); return }
        let parts = first.split(separator: " ")
        guard parts.count >= 2 else { conn.cancel(); return }

        let method = String(parts[0]).uppercased()
        var path = String(parts[1])
        if let q = path.firstIndex(of: "?") { path = String(path[..<q]) }
        path = path.removingPercentEncoding ?? path
        if path.isEmpty || path == "/" { path = "/index.html" }

        var rangeStart: Int64?
        var rangeEnd: Int64?
        for l in lines.dropFirst() {
            if l.lowercased().hasPrefix("range:") {
                let v = l.dropFirst("range:".count).trimmingCharacters(in: .whitespaces)
                if v.lowercased().hasPrefix("bytes=") {
                    let spec = v.dropFirst("bytes=".count)
                    let segs = spec.split(separator: "-", omittingEmptySubsequences: false)
                    if segs.count == 2 {
                        if let s = Int64(segs[0].trimmingCharacters(in: .whitespaces)) { rangeStart = s }
                        if let e = Int64(segs[1].trimmingCharacters(in: .whitespaces)) { rangeEnd = e }
                    }
                }
            }
        }

        let rel = String(path.dropFirst())
        let fileURL = root.appendingPathComponent(rel)
        guard fileURL.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path),
              let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let total = (attrs[.size] as? NSNumber)?.int64Value, total > 0 else {
            sendStatus(conn, 404, "Not Found")
            return
        }

        var start: Int64 = 0
        var end: Int64 = total - 1
        var status = "200 OK"
        var extra = ""
        if let s = rangeStart {
            start = max(0, s)
            if let e = rangeEnd { end = min(e, total - 1) }
            if start > end || start >= total {
                let h = "HTTP/1.1 416 Range Not Satisfiable\r\n"
                    + "Content-Range: bytes */\(total)\r\n"
                    + "Content-Length: 0\r\nConnection: close\r\n\r\n"
                conn.send(content: Data(h.utf8), completion: .contentProcessed { _ in conn.cancel() })
                return
            }
            status = "206 Partial Content"
            extra = "Content-Range: bytes \(start)-\(end)/\(total)\r\n"
        }
        let len = end - start + 1

        let headOut = "HTTP/1.1 \(status)\r\n"
            + "Content-Type: \(LocalServer.mime(path))\r\n"
            + "Content-Length: \(len)\r\n"
            + "Accept-Ranges: bytes\r\n"
            + "Cache-Control: no-store\r\n"
            + extra
            + "Connection: close\r\n\r\n"

        if method == "HEAD" {
            conn.send(content: Data(headOut.utf8), completion: .contentProcessed { _ in conn.cancel() })
            return
        }
        stream(conn, url: fileURL, offset: start, length: len, header: headOut)
    }

    private func stream(_ conn: NWConnection, url: URL, offset: Int64, length: Int64, header: String) {
        guard let fh = try? FileHandle(forReadingFrom: url) else { sendStatus(conn, 500, "Read Error"); return }
        try? fh.seek(toOffset: UInt64(offset))
        conn.send(content: Data(header.utf8), completion: .contentProcessed { err in
            if err != nil { try? fh.close(); conn.cancel(); return }
            self.streamChunks(conn, fh: fh, remaining: length)
        })
    }

    private func streamChunks(_ conn: NWConnection, fh: FileHandle, remaining: Int64) {
        if remaining <= 0 {
            try? fh.close()
            conn.cancel()
            return
        }
        let n = Int(min(remaining, 1 << 20))
        let data = fh.readData(ofLength: n)
        if data.isEmpty {
            try? fh.close()
            conn.cancel()
            return
        }
        conn.send(content: data, completion: .contentProcessed { err in
            if err != nil {
                try? fh.close()
                conn.cancel()
                return
            }
            self.streamChunks(conn, fh: fh, remaining: remaining - Int64(data.count))
        })
    }

    private func sendStatus(_ conn: NWConnection, _ code: Int, _ text: String) {
        let body = Data(text.utf8)
        let h = "HTTP/1.1 \(code) \(text)\r\n"
            + "Content-Type: text/plain; charset=utf-8\r\n"
            + "Content-Length: \(body.count)\r\n"
            + "Connection: close\r\n\r\n"
        var out = Data(h.utf8)
        out.append(body)
        conn.send(content: out, completion: .contentProcessed { _ in conn.cancel() })
    }

    static func mime(_ p: String) -> String {
        switch (p as NSString).pathExtension.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js": return "application/javascript"
        case "css": return "text/css"
        case "json": return "application/json"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "webp": return "image/webp"
        case "gif": return "image/gif"
        case "svg": return "image/svg+xml"
        case "ico": return "image/x-icon"
        case "mp3": return "audio/mpeg"
        case "ogg": return "audio/ogg"
        case "wav": return "audio/wav"
        case "m4a": return "audio/mp4"
        case "flac": return "audio/flac"
        case "mp4": return "video/mp4"
        case "webm": return "video/webm"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        case "ttf": return "font/ttf"
        default: return "application/octet-stream"
        }
    }
}
