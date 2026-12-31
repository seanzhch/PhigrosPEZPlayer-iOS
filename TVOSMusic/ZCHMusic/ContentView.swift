import SwiftUI
import Foundation

/// tvOS 焦点按钮：不做缩放、不外扩阴影，焦点高亮全部收在按钮边界内，
/// 并用 contentShape + focusable 保证遥控器一定能命中整个矩形区域。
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
        .focusable(true)
    }
}

struct ContentView: View {
    @EnvironmentObject var store: PlayerStore

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.06, blue: 0.11),
                         Color(red: 0.10, green: 0.06, blue: 0.17)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .focusable(false)

            if store.showingNowPlaying {
                NowPlayingView()
                    .environmentObject(store)
            } else {
                library
            }
        }
        .sheet(isPresented: $store.showingSettings) { settings }
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 34) {
            // 顶部栏：标题 + 状态 + 刷新/设置
            HStack(spacing: 32) {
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
                    Text("\(store.songs.count) 首歌曲 · 上下移动选歌，点按直接进入播放界面")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .focusable(false)

                Spacer(minLength: 40)
                    .focusable(false)

                TVButton { store.refreshCatalog() } label: {
                    Label("刷新曲库", systemImage: "arrow.clockwise")
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 28)
                        .frame(height: 64)
                }

                TVButton { store.showingSettings = true } label: {
                    Label("设置", systemImage: "gear")
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 28)
                        .frame(height: 64)
                }
            }

            // 分类筛选：按钮间距充分拉开
            HStack(spacing: 26) {
                ForEach(Song.Group.allCases) { g in
                    TVButton(baseFill: store.filter == g ? Color.cyan : Color.white.opacity(0.07)) {
                        store.filter = g
                    } label: {
                        Text(g.rawValue)
                            .font(.body.weight(.semibold))
                            .foregroundColor(store.filter == g ? .black : .primary)
                            .padding(.horizontal, 26)
                            .frame(height: 58)
                    }
                }
                Spacer(minLength: 0)
                    .focusable(false)
            }

            // 歌曲列表：行高 92 + 行距 26，焦点框绝不碰到相邻行
            ScrollView {
                LazyVStack(spacing: 26) {
                    ForEach(Array(store.filteredSongs.enumerated()), id: \.element.id) { idx, song in
                        let isCurrent = song.id == store.currentSong?.id
                        TVButton(baseFill: isCurrent ? Color.cyan.opacity(0.88) : Color.white.opacity(0.06)) {
                            if let realIndex = store.songs.firstIndex(where: { $0.id == song.id }) {
                                if isCurrent && store.isPlaying {
                                    // 已在播放这首歌：直接进唱片界面，不打断播放
                                    store.showingNowPlaying = true
                                } else {
                                    store.play(index: realIndex)
                                    store.showingNowPlaying = true
                                }
                            }
                        } label: {
                            HStack(spacing: 22) {
                                Text(String(format: "%03d", idx + 1))
                                    .font(.title3.monospacedDigit())
                                    .foregroundColor(isCurrent ? .black.opacity(0.8) : .secondary)
                                    .frame(width: 62)
                                Text(song.title)
                                    .font(.title3.weight(isCurrent ? .bold : .regular))
                                    .foregroundColor(isCurrent ? .black : .primary)
                                    .lineLimit(1)
                                Spacer(minLength: 24)
                                    .focusable(false)
                                Text(song.groupLabel)
                                    .font(.caption)
                                    .foregroundColor(isCurrent ? .black.opacity(0.7) : .secondary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .background(isCurrent ? Color.black.opacity(0.10) : Color.white.opacity(0.08))
                                    .clipShape(Capsule())
                                if isCurrent && store.isPlaying {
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
                .padding(.top, 4)
                .padding(.bottom, 60)
            }
        }
        .padding(.horizontal, 64)
        .padding(.vertical, 44)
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
                Text("修改后点「重新连接」，也可以在电脑 IP 变化时更新此地址。")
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
                TVButton { store.showingSettings = false } label: {
                    Text("返回")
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
    }
}
