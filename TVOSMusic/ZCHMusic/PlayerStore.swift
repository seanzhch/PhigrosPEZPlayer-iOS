import Foundation
import AVFoundation
import SwiftUI

@MainActor
final class PlayerStore: ObservableObject {
    @Published var songs: [Song] = []
    @Published var currentIndex = 0
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var shuffle = false
    @Published var repeatAll = true
    @Published var filter: Song.Group = .all
    @Published var isConnected = false
    @Published var message = "正在连接曲库…"
    @Published var showingSettings = false
    @Published var showingNowPlaying = false
    @Published var baseURL: String {
        didSet {
            let trimmed = Self.cleanBase(baseURL)
            if trimmed != baseURL { baseURL = trimmed }
            UserDefaults.standard.set(trimmed, forKey: "zch.baseURL")
        }
    }
    @Published var safeVolume: Float {
        didSet {
            player?.volume = safeVolume
            UserDefaults.standard.set(safeVolume, forKey: "zch.volume")
        }
    }

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var statusObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var catalogTask: URLSessionDataTask?

    private static func cleanBase(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasSuffix("/") { t.removeLast() }
        return t
    }

    init() {
        baseURL = Self.cleanBase(UserDefaults.standard.string(forKey: "zch.baseURL")
                                 ?? "http://192.168.50.63:8765")
        safeVolume = UserDefaults.standard.object(forKey: "zch.volume") as? Float ?? 0.35
        loadBundledSongs()
        refreshCatalog()
    }

    var currentSong: Song? {
        songs.isEmpty ? nil : songs[min(max(currentIndex, 0), songs.count - 1)]
    }

    var filteredSongs: [Song] {
        filter == .all ? songs : songs.filter { $0.group == filter }
    }

    var volumeLabel: String {
        String(format: "%.0f%%", safeVolume * 100)
    }

    private func loadBundledSongs() {
        guard let url = Bundle.main.url(forResource: "Songs", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Song].self, from: data) else { return }
        songs = list
        message = "内置曲库 \(list.count) 首 · 正在连接服务…"
    }

    func refreshCatalog() {
        guard let url = URL(string: baseURL + "/catalog.json") else { return }
        catalogTask?.cancel()
        catalogTask = URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            guard let data = data, error == nil,
                  let list = try? JSONDecoder().decode([Song].self, from: data) else {
                Task { @MainActor in
                    self?.isConnected = false
                    self?.message = self?.songs.isEmpty == true
                        ? "未连接音乐服务"
                        : "音乐服务未连接 · 显示内置 \(self?.songs.count ?? 0) 首"
                }
                return
            }
            Task { @MainActor in
                self?.songs = list
                self?.isConnected = true
                self?.message = "已连接 · \(list.count) 首"
            }
        }
        catalogTask?.resume()
    }

    private func songURL(_ song: Song) -> URL? {
        let encoded = song.f.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? song.f
        return URL(string: baseURL + "/song/" + encoded)
    }

    private func setupPlayer() {
        guard player == nil else { return }
        let p = AVPlayer()
        p.volume = safeVolume
        p.automaticallyWaitsToMinimizeStalling = false
        player = p
        timeObserver = p.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] t in
            Task { @MainActor in
                self?.currentTime = t.seconds.isFinite ? t.seconds : 0
                if let d = self?.player?.currentItem?.duration.seconds, d.isFinite, d > 0 {
                    self?.duration = d
                }
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.next(auto: true) }
        }
    }

    func play(index: Int) {
        guard !songs.isEmpty else { return }
        setupPlayer()
        currentIndex = (index + songs.count) % songs.count
        let song = songs[currentIndex]
        guard let url = songURL(song) else {
            message = "歌曲地址无效"
            return
        }
        let item = AVPlayerItem(url: url)
        // 先替换 currentItem，再用 [.initial, .new] 观察，避免漏掉已经 readyToPlay 的状态
        player?.replaceCurrentItem(with: item)
        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] observed, _ in
            Task { @MainActor in
                guard let self = self, observed === self.player?.currentItem else { return }
                switch observed.status {
                case .readyToPlay:
                    self.isConnected = true
                    self.duration = observed.duration.seconds.isFinite ? observed.duration.seconds : 0
                    self.message = "正在播放 · \(song.title)"
                    self.player?.play()
                    self.isPlaying = true
                case .failed:
                    self.isPlaying = false
                    self.message = "无法连接音乐服务，请运行「启动音乐服务.bat」"
                default:
                    break
                }
            }
        }
        currentTime = 0
        duration = 0
        isPlaying = true
        message = "加载中 · \(song.title)"
    }

    func toggle() {
        if isPlaying {
            player?.pause()
            isPlaying = false
        } else {
            if player?.currentItem == nil {
                play(index: currentIndex)
            } else {
                player?.play()
                isPlaying = true
            }
        }
    }

    func next(auto: Bool = false) {
        guard !songs.isEmpty else { return }
        if auto && !repeatAll && currentIndex >= songs.count - 1 {
            player?.pause()
            isPlaying = false
            return
        }
        let nextIndex: Int
        if shuffle && songs.count > 1 {
            var r = Int.random(in: 0..<songs.count)
            if r == currentIndex { r = (r + 1) % songs.count }
            nextIndex = r
        } else {
            nextIndex = currentIndex + 1
        }
        play(index: nextIndex)
    }

    func previous() {
        guard !songs.isEmpty else { return }
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        play(index: currentIndex - 1)
    }

    func seek(to seconds: Double) {
        guard let p = player, duration > 0 else { return }
        let clamped = min(max(seconds, 0), duration)
        p.seek(to: CMTime(seconds: clamped, preferredTimescale: 600))
        currentTime = clamped
    }

    func skip(_ seconds: Double) {
        seek(to: currentTime + seconds)
    }

    func cycleVolume() {
        let steps: [Float] = [0.15, 0.25, 0.35, 0.5, 0.7, 1.0]
        if let idx = steps.firstIndex(where: { $0 > safeVolume + 0.01 }) {
            safeVolume = steps[idx]
        } else {
            safeVolume = steps[0]
        }
    }
}
