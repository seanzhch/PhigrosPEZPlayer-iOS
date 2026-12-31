import SwiftUI
import Foundation

struct TVButton<Content: View>: View {
    @Environment(\.isFocused) private var focused
    let action: () -> Void
    let label: () -> Content

    init(action: @escaping () -> Void, @ViewBuilder label: @escaping () -> Content) {
        self.action = action
        self.label = label
    }

    var body: some View {
        Button(action: action) {
            label()
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(focused ? Color.white.opacity(0.18) : Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(focused ? Color.white.opacity(0.95) : Color.white.opacity(0.12),
                                lineWidth: focused ? 3 : 1)
                )
                .shadow(color: focused ? Color.white.opacity(0.16) : .clear, radius: focused ? 10 : 0)
        }
        .buttonStyle(.plain)
    }
}

struct ContentView: View {
    @EnvironmentObject var store: PlayerStore

    private let accents: [(Color, Color)] = [
        (.cyan, .indigo), (.pink, .purple), (.orange, .red),
        (.mint, .teal), (.blue, .indigo), (.yellow, .orange)
    ]

    private func accent(for text: String) -> (Color, Color) {
        let h = text.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return accents[abs(h) % accents.count]
    }

    private func timeText(_ t: Double) -> String {
        guard t.isFinite && t > 0 else { return "0:00" }
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.06, blue: 0.11),
                         Color(red: 0.09, green: 0.06, blue: 0.16)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            if store.showingNowPlaying {
                NowPlayingView()
                    .environmentObject(store)
            } else {
                HStack(alignment: .top, spacing: 44) {
                    nowPlaying
                        .frame(width: 620)
                    library
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(40)
            }
        }
        .sheet(isPresented: $store.showingSettings) { settings }
    }

    private var nowPlaying: some View {
        let song = store.currentSong
        let colors = accent(for: song?.title ?? "ZCH")
        return VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 18) {
                Circle()
                    .fill(store.isConnected ? Color.green : Color.orange)
                    .frame(width: 12, height: 12)
                Text(store.message)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                TVButton { store.showingNowPlaying = true } label: {
                    Label("播放界面", systemImage: "music.quarternote.3")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                }
            }

            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: [colors.0.opacity(0.85), colors.1.opacity(0.85)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color.white.opacity(0.22), Color.clear],
                               center: .topLeading, startRadius: 10, endRadius: 380)
                VStack(alignment: .leading, spacing: 12) {
                    if let s = song {
                        Text(s.groupLabel.uppercased())
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .background(Color.black.opacity(0.30))
                            .clipShape(Capsule())
                        Text(s.title)
                            .font(.system(size: 34, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(3)
                            .shadow(radius: 4)
                    } else {
                        Text("ZCH MUSIC")
                            .font(.system(size: 38, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .padding(28)
            }
            .frame(height: 280)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28)
                .stroke(Color.white.opacity(0.14), lineWidth: 1))

            VStack(spacing: 8) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule().fill(colors.0)
                            .frame(width: geo.size.width * progressRatio)
                    }
                }
                .frame(height: 8)
                HStack {
                    Text(timeText(store.currentTime)).font(.caption).monospacedDigit()
                    Spacer()
                    Text(timeText(store.duration)).font(.caption).monospacedDigit()
                }
                .foregroundColor(.secondary)
            }

            HStack(spacing: 28) {
                TVButton { store.skip(-15) } label: {
                    Image(systemName: "gobackward.15").font(.title2).frame(width: 64, height: 60)
                }
                TVButton { store.previous() } label: {
                    Image(systemName: "backward.fill").font(.title2).frame(width: 64, height: 60)
                }
                TVButton { store.toggle() } label: {
                    Image(systemName: store.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .frame(width: 96, height: 60)
                }
                TVButton { store.next() } label: {
                    Image(systemName: "forward.fill").font(.title2).frame(width: 64, height: 60)
                }
                TVButton { store.skip(15) } label: {
                    Image(systemName: "goforward.15").font(.title2).frame(width: 64, height: 60)
                }
            }

            HStack(spacing: 24) {
                TVButton { store.shuffle.toggle() } label: {
                    Label("随机", systemImage: "shuffle")
                        .font(.caption).foregroundColor(store.shuffle ? colors.0 : .secondary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                TVButton { store.repeatAll.toggle() } label: {
                    Label("循环", systemImage: "repeat")
                        .font(.caption).foregroundColor(store.repeatAll ? colors.0 : .secondary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                TVButton { store.cycleVolume() } label: {
                    Label("音量 \(store.volumeLabel)", systemImage: "speaker.wave.2")
                        .font(.caption).foregroundColor(.primary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
            }

            Spacer(minLength: 0)
            Text("遥控器播放/暂停键可控制播放 · 音量建议先从低档开始")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private var progressRatio: Double {
        guard store.duration > 0 else { return 0 }
        return min(max(store.currentTime / store.duration, 0), 1)
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("ZCH MUSIC")
                        .font(.system(size: 40, weight: .heavy))
                    Text("\(store.songs.count) 首歌曲 · 遥控器上下选择，点按播放")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                TVButton { store.refreshCatalog() } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                        .font(.caption).padding(.horizontal, 16).frame(height: 48)
                }
                TVButton { store.showingSettings = true } label: {
                    Label("设置", systemImage: "gear")
                        .font(.caption).padding(.horizontal, 16).frame(height: 48)
                }
            }
            .padding(.horizontal, 4)

            HStack(spacing: 18) {
                ForEach(Song.Group.allCases) { g in
                    TVButton { store.filter = g } label: {
                        Text(g.rawValue)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(store.filter == g ? .black : .primary)
                            .padding(.horizontal, 18)
                            .frame(height: 42)
                            .background(store.filter == g ? Color.cyan : Color.clear)
                            .clipShape(Capsule())
                    }
                }
                Spacer()
            }

            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(Array(store.filteredSongs.enumerated()), id: \.element.id) { idx, song in
                        let isCurrent = song.id == store.currentSong?.id
                        TVButton { store.play(index: store.songs.firstIndex(where: { $0.id == song.id }) ?? 0) } label: {
                            HStack(spacing: 16) {
                                Text(String(format: "%03d", idx + 1))
                                    .font(.caption.monospacedDigit())
                                    .foregroundColor(isCurrent ? .black : .secondary)
                                    .frame(width: 40)
                                Text(song.title)
                                    .font(.body.weight(isCurrent ? .bold : .regular))
                                    .foregroundColor(isCurrent ? .black : .primary)
                                    .lineLimit(1)
                                Spacer()
                                Text(song.groupLabel)
                                    .font(.caption2)
                                    .foregroundColor(isCurrent ? .black.opacity(0.7) : .secondary)
                                if isCurrent && store.isPlaying {
                                    Image(systemName: "waveform")
                                        .foregroundColor(.black)
                                }
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 56)
                            .background(isCurrent ? Color.cyan.opacity(0.85) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .padding(.bottom, 40)
            }
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("音乐服务设置")
                .font(.title.weight(.bold))
            Text("在电脑上运行「启动音乐服务.bat」，并让 Apple TV 与电脑连接同一 Wi-Fi。")
                .font(.caption)
                .foregroundColor(.secondary)
            VStack(alignment: .leading, spacing: 8) {
                Text("服务地址").font(.caption).foregroundColor(.secondary)
                TextField("http://192.168.50.63:8765", text: $store.baseURL)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .padding(.horizontal, 16)
                    .frame(height: 52)
                    .background(Color.white.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.25), lineWidth: 1)
                    )
                Text("修改后点「重新连接」，也可以在电脑 IP 变化时更新此地址。")
                    .font(.caption2).foregroundColor(.secondary)
            }
            HStack(spacing: 28) {
                TVButton {
                    store.refreshCatalog()
                    store.showingSettings = false
                } label: {
                    Text("重新连接").padding(.horizontal, 30).frame(height: 56)
                }
                TVButton { store.showingSettings = false } label: {
                    Text("返回").padding(.horizontal, 30).frame(height: 56)
                }
            }
            Spacer()
        }
        .padding(50)
        .frame(width: 900, height: 560)
        .background(Color(red: 0.08, green: 0.10, blue: 0.16))
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }
}
