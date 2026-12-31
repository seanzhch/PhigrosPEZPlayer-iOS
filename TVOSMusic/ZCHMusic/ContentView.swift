import SwiftUI
import Foundation

/// tvOS 焦点按钮：不做缩放、不外扩阴影，焦点高亮全部收在按钮边界内。
struct TVButton<Content: View>: View {
    @Environment(\.isFocused) private var focused
    let action: () -> Void
    let baseFill: Color
    let label: () -> Content

    init(action: @escaping () -> Void,
         baseFill: Color = Color.white.opacity(0.07),
         @ViewBuilder label: @escaping () -> Content) {
        self.action = action
        self.baseFill = baseFill
        self.label = label
    }

    var body: some View {
        Button(action: action) {
            label()
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .fill(focused ? Color.white.opacity(0.24) : baseFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(focused ? Color.white : Color.white.opacity(0.16),
                                lineWidth: focused ? 3 : 1)
                        .padding(focused ? 2 : 0)
                )
                .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }
}

/// 独立歌曲行，避免编译器对大视图树类型检查超时
private struct SongRow: View {
    let index: Int
    let song: Song
    let isCurrent: Bool
    let isPlaying: Bool
    let onSelect: () -> Void

    var body: some View {
        let fill: Color = isCurrent ? Color.cyan.opacity(0.88) : Color.white.opacity(0.06)
        TVButton(action: onSelect, baseFill: fill) {
            HStack(spacing: 22) {
                Text(String(format: "%03d", index))
                    .font(.title3.monospacedDigit())
                    .foregroundColor(isCurrent ? .black.opacity(0.8) : .secondary)
                    .frame(width: 62)
                Text(song.title)
                    .font(.title3.weight(isCurrent ? .bold : .regular))
                    .foregroundColor(isCurrent ? .black : .primary)
                    .lineLimit(1)
                Spacer(minLength: 24)
                Text(song.groupLabel)
                    .font(.caption)
                    .foregroundColor(isCurrent ? .black.opacity(0.7) : .secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(isCurrent ? Color.black.opacity(0.10) : Color.white.opacity(0.08))
                    .clipShape(Capsule())
                if isCurrent && isPlaying {
                    Image(systemName: "waveform")
                        .font(.title3)
                        .foregroundColor(.black)
                        .frame(width: 30)
                } else {
                    Image(systemName: "play.circle")
                        .font(.title3)
                        .foregroundColor(.secondary)
                        .frame(width: 30)
                }
            }
            .padding(.horizontal, 26)
            .frame(height: 92)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var store: PlayerStore
    @FocusState private var focusedGroup: Song.Group?
    @State private var anchorSongID: String?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.06, blue: 0.11),
                         Color(red: 0.10, green: 0.06, blue: 0.17)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            // 曲库常驻不销毁，返回时保留滚动位置；仅在播放界面显示时禁用焦点
            library
                .opacity(store.showingNowPlaying ? 0 : 1)
                .disabled(store.showingNowPlaying)
                .allowsHitTesting(!store.showingNowPlaying)

            if store.showingNowPlaying {
                NowPlayingView()
                    .environmentObject(store)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .trailing).combined(with: .opacity)
                    ))
            }
        }
        .animation(.easeInOut(duration: 0.35), value: store.showingNowPlaying)
        .onExitCommand { handleMenuKey() }
        .sheet(isPresented: $store.showingSettings) { settings }
    }

    private func handleMenuKey() {
        if store.showingNowPlaying {
            withAnimation(.easeInOut(duration: 0.35)) {
                store.showingNowPlaying = false
            }
        } else {
            backToCategories()
        }
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 28) {
            topBar
            categoryBar
            songList
        }
        .padding(.horizontal, 64)
        .padding(.vertical, 40)
    }

    private var topBar: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 16) {
                    Circle()
                        .fill(store.isConnected ? Color.green : Color.orange)
                        .frame(width: 14, height: 14)
                    Text("ZCH MUSIC")
                        .font(.system(size: 44, weight: .heavy))
                }
                Text(store.message)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Text("\(store.songs.count) 首歌曲 · 点按直接进入播放界面，返回键回到分类选择")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer(minLength: 20)
            Text(store.isConnected ? "曲库已连接" : "离线")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    /// 分类与「刷新曲库 / 设置」放在同一条水平焦点链上，遥控器左右/上下都能到达
    private var categoryBar: some View {
        HStack(spacing: 22) {
            ForEach(Song.Group.allCases) { g in
                categoryButton(g)
            }
            Spacer(minLength: 16)
            TVButton { store.refreshCatalog() } label: {
                Label("刷新曲库", systemImage: "arrow.clockwise")
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 22)
                    .frame(height: 58)
            }
            TVButton { store.showingSettings = true } label: {
                Label("设置", systemImage: "gear")
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 22)
                    .frame(height: 58)
            }
        }
    }

    private func categoryButton(_ g: Song.Group) -> some View {
        let active = store.filter == g
        let fill: Color = active ? Color.cyan : Color.white.opacity(0.07)
        return TVButton(action: { store.filter = g }, baseFill: fill) {
            Text(g.rawValue)
                .font(.body.weight(.semibold))
                .foregroundColor(active ? .black : .primary)
                .padding(.horizontal, 26)
                .frame(height: 58)
        }
        .focused($focusedGroup, equals: g)
    }

    private var songList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 26) {
                    ForEach(Array(store.filteredSongs.enumerated()), id: \.element.id) { idx, song in
                        SongRow(
                            index: idx + 1,
                            song: song,
                            isCurrent: song.id == store.currentSong?.id,
                            isPlaying: store.isPlaying
                        ) {
                            select(song)
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 60)
            }
            .focusSection()
            .onChange(of: store.showingNowPlaying) { showing in
                if !showing, let id = anchorSongID {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
    }

    private func backToCategories() {
        withAnimation(.easeInOut(duration: 0.25)) {
            store.filter = .all
        }
        focusedGroup = .all
    }

    private func select(_ song: Song) {
        guard let realIndex = store.songs.firstIndex(where: { $0.id == song.id }) else { return }
        anchorSongID = song.id
        if !(song.id == store.currentSong?.id && store.isPlaying) {
            store.play(index: realIndex)
        }
        withAnimation(.easeInOut(duration: 0.35)) {
            store.showingNowPlaying = true
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 30) {
            Text("音乐服务设置")
                .font(.title.weight(.bold))
            Text("在电脑上运行「启动音乐服务.bat」，并让 Apple TV 与电脑连接同一 Wi-Fi。")
                .font(.body)
                .foregroundColor(.secondary)
            VStack(alignment: .leading, spacing: 12) {
                Text("服务地址").font(.headline).foregroundColor(.secondary)
                TextField("http://192.168.50.63:8765", text: $store.baseURL)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .padding(.horizontal, 20)
                    .frame(height: 64)
                    .background(Color.white.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.white.opacity(0.30), lineWidth: 1)
                    )
                Text("修改后点「重新连接」，也可以在电脑 IP 变化时更新此地址；按遥控器返回键关闭设置。")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            HStack(spacing: 40) {
                TVButton {
                    store.refreshCatalog()
                    store.showingSettings = false
                } label: {
                    Text("重新连接")
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 36).frame(height: 66)
                }
            }
            Spacer()
        }
        .padding(56)
        .frame(width: 980, height: 600)
        .background(Color(red: 0.08, green: 0.10, blue: 0.16))
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .onExitCommand {
            withAnimation(.easeInOut(duration: 0.25)) {
                store.showingSettings = false
            }
        }
    }
}
