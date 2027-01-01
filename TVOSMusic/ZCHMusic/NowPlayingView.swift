import SwiftUI
import Foundation
import UIKit

/// 以约 30°/秒（12 秒一圈）驱动唱片旋转；暂停时停在当前角度，恢复后继续。
final class DiscSpin: ObservableObject {
    @Published var degrees: Double = 0
    private var timer: Timer?
    private var last = Date()

    var isPlaying = false {
        didSet {
            if isPlaying { start() } else { stop() }
        }
    }

    private func start() {
        guard timer == nil else { return }
        last = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 0.033, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let now = Date()
            let dt = min(max(now.timeIntervalSince(self.last), 0), 0.1)
            self.last = now
            self.degrees = (self.degrees + dt * 30.0).truncatingRemainder(dividingBy: 360.0)
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }

    deinit { stop() }
}

struct VinylDisc: View {
    let title: String
    let colors: (Color, Color)
    @ObservedObject var spin: DiscSpin

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.03, green: 0.03, blue: 0.04))
                .shadow(color: .black.opacity(0.7), radius: 32, y: 18)

            ForEach(0..<16, id: \.self) { i in
                Circle()
                    .stroke(Color.white.opacity(i % 4 == 0 ? 0.12 : 0.055), lineWidth: 1)
                    .scaleEffect(0.37 + CGFloat(i) * 0.039)
            }

            Circle()
                .fill(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            .white.opacity(0.00),
                            .white.opacity(0.11),
                            .white.opacity(0.00),
                            .white.opacity(0.06),
                            .white.opacity(0.00)
                        ]),
                        center: .center
                    )
                )
                .scaleEffect(0.96)

            Circle()
                .fill(LinearGradient(colors: [colors.0, colors.1],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .scaleEffect(0.34)
            Circle()
                .stroke(Color.white.opacity(0.4), lineWidth: 2)
                .scaleEffect(0.34)

            Text(title.isEmpty ? "ZCH" : String(title.prefix(2)))
                .font(.system(size: 34, weight: .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .shadow(radius: 2)

            Circle()
                .fill(Color(red: 0.05, green: 0.05, blue: 0.06))
                .frame(width: 24, height: 24)
                .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))

            // 一个随盘转动的标记点，让旋转更直观
            Circle()
                .fill(Color.white.opacity(0.75))
                .frame(width: 8, height: 8)
                .offset(y: -140)
        }
        .rotationEffect(.degrees(spin.degrees))
    }
}

/// tvOS 原生 UISlider 包装：Siri Remote 触摸板左右滑动、左右键均可连续拖动进度
private struct TVSlider: UIViewRepresentable {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let accent: UIColor

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject {
        var parent: TVSlider
        init(_ p: TVSlider) {
            parent = p
            super.init()
        }
        @objc func changed(_ slider: UISlider) {
            parent.value = Double(slider.value)
        }
    }

    func makeUIView(context: Context) -> UISlider {
        let s = UISlider()
        s.minimumValue = Float(range.lowerBound)
        s.maximumValue = Float(range.upperBound)
        s.minimumTrackTintColor = accent
        s.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.18)
        s.thumbTintColor = .white
        s.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return s
    }

    func updateUIView(_ uiView: UISlider, context: Context) {
        uiView.minimumValue = Float(range.lowerBound)
        uiView.maximumValue = Float(range.upperBound)
        uiView.minimumTrackTintColor = accent
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        // 拖动中避免播放定时器把滑块拉回旧位置
        if abs(Double(uiView.value) - clamped) > 0.25 {
            uiView.setValue(Float(clamped), animated: false)
        }
    }
}

private struct SeekBar: View {
    @EnvironmentObject var store: PlayerStore
    let accent: UIColor

    private var total: Double { store.duration > 0 ? store.duration : 1 }

    var body: some View {
        TVSlider(
            value: Binding(
                get: { store.duration > 0 ? min(max(store.currentTime, 0), store.duration) : 0 },
                set: { store.seek(to: $0) }
            ),
            range: 0...total,
            accent: accent
        )
        .frame(height: 60)
        .padding(.horizontal, 18)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        )
    }
}

struct NowPlayingView: View {
    @EnvironmentObject var store: PlayerStore
    @StateObject private var spin = DiscSpin()

    private let accents: [(Color, Color)] = [
        (.cyan, .indigo), (.pink, .purple), (.orange, .red),
        (.mint, .teal), (.blue, .indigo), (.yellow, .orange)
    ]
    private let uiAccents: [UIColor] = [
        .systemCyan, .systemPink, .systemOrange,
        .systemMint, .systemBlue, .systemYellow
    ]

    private func accent(for text: String) -> (Color, Color) {
        let h = text.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return accents[abs(h) % accents.count]
    }

    private func uiAccent(for text: String) -> UIColor {
        let h = text.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return uiAccents[abs(h) % uiAccents.count]
    }

    private func timeText(_ t: Double) -> String {
        guard t.isFinite && t > 0 else { return "0:00" }
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    var body: some View {
        let song = store.currentSong
        let colors = accent(for: song?.title ?? "ZCH")

        ZStack {
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.07, blue: 0.13),
                         colors.1.opacity(0.30),
                         Color(red: 0.04, green: 0.04, blue: 0.09)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            VStack(spacing: 36) {
                HStack(spacing: 36) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("正在播放")
                            .font(.title3.weight(.bold))
                        Text(store.message)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 24)
                    HStack(spacing: 10) {
                        Circle()
                            .fill(store.isConnected ? Color.green : Color.orange)
                            .frame(width: 10, height: 10)
                        Text(store.isConnected ? "曲库已连接" : "离线")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                HStack(alignment: .center, spacing: 72) {
                    ZStack {
                        VinylDisc(title: song?.title ?? "ZCH", colors: colors, spin: spin)
                            .frame(width: 500, height: 500)
                        // 唱臂（不随唱片旋转）
                        VStack(spacing: 0) {
                            Circle()
                                .fill(Color(red: 0.55, green: 0.57, blue: 0.62))
                                .frame(width: 28, height: 28)
                            Rectangle()
                                .fill(Color(red: 0.62, green: 0.64, blue: 0.69))
                                .frame(width: 8, height: 190)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.white.opacity(0.85))
                                .frame(width: 24, height: 12)
                        }
                        .rotationEffect(.degrees(-32))
                        .offset(x: 200, y: -125)
                        .shadow(radius: 6)
                    }
                    .frame(width: 540, height: 540)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 32) {
                        if let s = song {
                            Text(s.groupLabel.uppercased())
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 14).padding(.vertical, 6)
                                .background(Color.black.opacity(0.35))
                                .clipShape(Capsule())
                            Text(s.title)
                                .font(.system(size: 44, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(3)
                            Text("第 \(store.currentIndex + 1) / \(store.songs.count) 首")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        } else {
                            Text("ZCH MUSIC")
                                .font(.system(size: 44, weight: .bold))
                                .foregroundColor(.white)
                        }

                        VStack(spacing: 10) {
                            HStack {
                                Text(timeText(store.currentTime)).font(.caption).monospacedDigit()
                                Spacer()
                                Text(timeText(store.duration)).font(.caption).monospacedDigit()
                            }
                            .foregroundColor(.secondary)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)

                            SeekBar(accent: uiAccent(for: song?.title ?? "ZCH"))
                                .environmentObject(store)
                                .frame(height: 60)
                        }

                        HStack(spacing: 36) {
                            TVButton { store.skip(-15) } label: {
                                Image(systemName: "gobackward.15")
                                    .font(.title2).frame(width: 82, height: 76)
                            }
                            TVButton { store.previous() } label: {
                                Image(systemName: "backward.fill")
                                    .font(.title2).frame(width: 82, height: 76)
                            }
                            TVButton { store.toggle() } label: {
                                Image(systemName: store.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 34, weight: .bold))
                                    .frame(width: 114, height: 76)
                            }
                            TVButton { store.next() } label: {
                                Image(systemName: "forward.fill")
                                    .font(.title2).frame(width: 82, height: 76)
                            }
                            TVButton { store.skip(15) } label: {
                                Image(systemName: "goforward.15")
                                    .font(.title2).frame(width: 82, height: 76)
                            }
                        }

                        HStack(spacing: 32) {
                            TVButton { store.shuffle.toggle() } label: {
                                Label("随机", systemImage: "shuffle")
                                    .font(.body)
                                    .foregroundColor(store.shuffle ? colors.0 : .secondary)
                                    .frame(maxWidth: .infinity, minHeight: 64)
                            }
                            TVButton { store.repeatAll.toggle() } label: {
                                Label("循环", systemImage: "repeat")
                                    .font(.body)
                                    .foregroundColor(store.repeatAll ? colors.0 : .secondary)
                                    .frame(maxWidth: .infinity, minHeight: 64)
                            }
                            TVButton { store.cycleVolume() } label: {
                                Label("音量 \(store.volumeLabel)", systemImage: "speaker.wave.2")
                                    .font(.body).foregroundColor(.primary)
                                    .frame(maxWidth: .infinity, minHeight: 64)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                Spacer(minLength: 0)
                Text("遥控器返回键回到曲库 · 进度条聚焦后左右键/触摸板滑动可调整进度 · 音量建议先从低档开始")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .padding(52)
        }
        .onAppear { spin.isPlaying = store.isPlaying }
        .onReceive(store.$isPlaying) { playing in spin.isPlaying = playing }
        .onDisappear { spin.isPlaying = false }
    }
}
