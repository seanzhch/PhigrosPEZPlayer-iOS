import SwiftUI
import AVKit

struct VideoItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct DocumentView: View {
    @ObservedObject var store: BrowserStore
    @State private var playingVideo: VideoItem?

    var body: some View {
        ZStack {
            if store.page.blocks.isEmpty && !store.isLoading {
                VStack(spacing: 24) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 56))
                        .foregroundColor(.white.opacity(0.4))
                    Text("此页面没有可解析的内容")
                        .font(.system(size: 26))
                        .foregroundColor(.white.opacity(0.7))
                    Text("可在设置中开启解析代理，或打开其他网址")
                        .font(.system(size: 19))
                        .foregroundColor(.white.opacity(0.45))
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        Text(store.page.title)
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(2)

                        Text(store.page.sourceURL)
                            .font(.system(size: 16))
                            .foregroundColor(.white.opacity(0.5))
                            .lineLimit(1)

                        ForEach(store.page.blocks) { block in
                            PageBlockView(block: block,
                                          onOpen: { store.open($0) },
                                          onVideo: { playingVideo = VideoItem(url: $0) })
                        }
                        Color.clear.frame(height: 60)
                    }
                    .padding(.horizontal, 56)
                    .padding(.top, 28)
                }
            }
        }
        .sheet(item: $playingVideo) { item in
            VideoPlayerView(url: item.url)
        }
    }
}

private struct PageBlockView: View {
    let block: PageBlock
    let onOpen: (String) -> Void
    let onVideo: (URL) -> Void

    var body: some View {
        switch block.kind {
        case .heading:
            Text(block.text)
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(.white)
                .padding(.top, 12)
        case .paragraph:
            Text(block.text)
                .font(.system(size: 21))
                .foregroundColor(.white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6)
        case .info:
            Text(block.text)
                .font(.system(size: 20))
                .foregroundColor(.white.opacity(0.6))
        case .link:
            TVButton(action: { onOpen(block.url) }, baseFill: Color.white.opacity(0.07)) {
                HStack(spacing: 16) {
                    Image(systemName: "link")
                        .font(.system(size: 20))
                        .foregroundColor(.blue.opacity(0.9))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(block.text)
                            .font(.system(size: 22, weight: .medium))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Text(block.url)
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.horizontal, 8)
            }
            .frame(minHeight: 78)
        case .image:
            RemoteImageView(url: block.url)
        case .video:
            if let url = URL(string: block.url) {
                TVButton(action: { onVideo(url) },
                         baseFill: Color.blue.opacity(0.25), accent: .white) {
                    HStack(spacing: 16) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 32))
                            .foregroundColor(.white)
                        Text("播放视频：\(block.text)")
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                }
                .frame(height: 84)
            }
        }
    }
}

private struct RemoteImageView: View {
    let url: String
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let img = image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 900, maxHeight: 520)
                    .cornerRadius(16)
            } else if failed {
                Text("图片无法显示")
                    .font(.system(size: 18))
                    .foregroundColor(.white.opacity(0.4))
                    .frame(height: 60)
            } else {
                Text("图片加载中…")
                    .font(.system(size: 18))
                    .foregroundColor(.white.opacity(0.45))
                    .frame(height: 60)
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard let u = URL(string: url) else { failed = true; return }
        var req = URLRequest(url: u)
        req.setValue(BrowserStore.desktopUA, forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 12
        URLSession.shared.dataTask(with: req) { data, _, error in
            if error == nil, let data = data, let img = UIImage(data: data) {
                DispatchQueue.main.async { self.image = img }
            } else {
                DispatchQueue.main.async { self.failed = true }
            }
        }.resume()
    }
}

private struct VideoPlayerView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = AVPlayer(url: url)
        vc.player?.play()
        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {}
}
