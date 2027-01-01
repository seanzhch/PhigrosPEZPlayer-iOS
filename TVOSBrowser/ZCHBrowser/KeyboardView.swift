import SwiftUI

struct KeyboardView: View {
    @ObservedObject var store: BrowserStore
    let title: String
    let onDone: () -> Void
    let onCancel: () -> Void

    @State private var uppercase = false
    @State private var symbols = false

    private let letters1 = ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"]
    private let letters2 = ["a", "s", "d", "f", "g", "h", "j", "k", "l"]
    private let letters3 = ["z", "x", "c", "v", "b", "n", "m"]
    private let sym1 = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
    private let sym2 = ["-", "=", "/", ":", ".", ",", "_", "?", "&", "@"]
    private let sym3 = ["(", ")", "#", "%", "+", ";", "'", "!", "*", "~"]

    private func insert(_ text: String) {
        store.addressText += text
    }

    private func keyCap(_ char: String, width: CGFloat = 86) -> some View {
        TVButton(action: { insert(char) }, baseFill: Color.white.opacity(0.10)) {
            Text(char)
                .font(.system(size: 30, weight: .medium))
                .foregroundColor(.white)
        }
        .frame(width: width, height: 70)
    }

    var body: some View {
        VStack(spacing: 22) {
            HStack(spacing: 24) {
                Text(title)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))

                Spacer()

                Text(store.addressText.isEmpty ? "例如 baidu.com 或 搜索内容" : String(store.addressText.suffix(70)))
                    .font(.system(size: 24))
                    .foregroundColor(store.addressText.isEmpty ? .white.opacity(0.45) : .white)
                    .lineLimit(1)
                    .frame(minWidth: 620, maxWidth: 980, minHeight: 60, alignment: .leading)
                    .padding(.horizontal, 24)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color.black.opacity(0.35))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.white.opacity(0.18), lineWidth: 1)
                    )
            }

            HStack(spacing: 14) {
                Text("快捷后缀")
                    .font(.system(size: 20))
                    .foregroundColor(.white.opacity(0.6))
                ForEach([".com", ".cn", ".net", ".org", "https://", "http://"], id: \.self) { piece in
                    TVButton(action: { insert(piece) }, baseFill: Color.white.opacity(0.06)) {
                        Text(piece)
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    .frame(width: 120, height: 48)
                }
            }

            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    ForEach(symbols ? sym1 : letters1, id: \.self) { ch in
                        keyCap(symbols ? ch : (uppercase ? ch.uppercased() : ch))
                    }
                }
                HStack(spacing: 14) {
                    ForEach(symbols ? sym2 : letters2, id: \.self) { ch in
                        keyCap(symbols ? ch : (uppercase ? ch.uppercased() : ch))
                    }
                }
                HStack(spacing: 14) {
                    ForEach(symbols ? sym3 : letters3, id: \.self) { ch in
                        keyCap(symbols ? ch : (uppercase ? ch.uppercased() : ch))
                    }
                }

                HStack(spacing: 14) {
                    TVButton(action: { symbols.toggle() }, baseFill: Color.white.opacity(0.10)) {
                        Text(symbols ? "ABC" : "123")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 110, height: 70)

                    if !symbols {
                        TVButton(action: { uppercase.toggle() }, baseFill: Color.white.opacity(0.10)) {
                            Text(uppercase ? "Aa ✓" : "Aa")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .frame(width: 110, height: 70)
                    }

                    TVButton(action: { insert(" ") }, baseFill: Color.white.opacity(0.10)) {
                        Text("空格")
                            .font(.system(size: 24))
                            .foregroundColor(.white)
                    }
                    .frame(width: 150, height: 70)

                    TVButton(action: {
                        if !store.addressText.isEmpty { store.addressText.removeLast() }
                    }, baseFill: Color.white.opacity(0.10)) {
                        Text("删除")
                            .font(.system(size: 24))
                            .foregroundColor(.white)
                    }
                    .frame(width: 130, height: 70)

                    TVButton(action: {
                        if let s = UIPasteboard.general.string, !s.isEmpty {
                            store.addressText = s.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    }, baseFill: Color.white.opacity(0.10)) {
                        Text("粘贴")
                            .font(.system(size: 24))
                            .foregroundColor(.white)
                    }
                    .frame(width: 130, height: 70)

                    TVButton(action: { store.addressText = "" }, baseFill: Color.white.opacity(0.10)) {
                        Text("清空")
                            .font(.system(size: 24))
                            .foregroundColor(.white)
                    }
                    .frame(width: 130, height: 70)

                    TVButton(action: {
                        let target = store.addressText
                        onDone()
                        store.open(target)
                    }, baseFill: Color.blue.opacity(0.55), accent: Color.white) {
                        HStack(spacing: 10) {
                            Image(systemName: "arrow.right.circle.fill")
                            Text("前往")
                                .font(.system(size: 26, weight: .semibold))
                        }
                        .foregroundColor(.white)
                    }
                    .frame(width: 190, height: 70)
                }
            }

            HStack(spacing: 24) {
                TVButton(action: onCancel, baseFill: Color.white.opacity(0.06)) {
                    Text("返回（遥控器菜单键也可）")
                        .font(.system(size: 20))
                        .foregroundColor(.white.opacity(0.75))
                }
                .frame(width: 360, height: 50)
                Spacer()
            }
        }
        .padding(.horizontal, 60)
        .padding(.vertical, 32)
        .background(Color.black.opacity(0.96).ignoresSafeArea())
        .onExitCommand { onCancel() }
    }
}
