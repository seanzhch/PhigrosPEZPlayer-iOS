import SwiftUI

enum KeyboardTarget {
    case address
    case proxy
}

struct ContentView: View {
    @StateObject private var store = BrowserStore()
    @State private var showStartPage = true
    @State private var showKeyboard = false
    @State private var showSettings = false
    @State private var keyboardTarget: KeyboardTarget = .address
    @State private var toast: String?

    private func openAddress(_ raw: String) {
        store.open(raw)
        showStartPage = false
        showKeyboard = false
        showSettings = false
    }

    private func editAddress(clearFirst: Bool) {
        if clearFirst {
            store.addressText = ""
        } else if !store.currentURLString.isEmpty {
            store.addressText = store.currentURLString
        }
        keyboardTarget = .address
        showKeyboard = true
    }

    private func editProxy() {
        store.addressText = store.proxyBase
        keyboardTarget = .proxy
        showKeyboard = true
    }

    private func flash(_ message: String) {
        toast = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if toast == message { toast = nil }
        }
    }

    private func finishKeyboard() {
        let value = store.addressText
        if keyboardTarget == .proxy {
            store.setProxyBase(value)
            showSettings = true
            flash("代理地址已保存")
        } else {
            openAddress(value)
            return
        }
        showKeyboard = false
    }

    private func backAction() {
        if showKeyboard {
            showKeyboard = false
        } else if showSettings {
            showSettings = false
        } else if !showStartPage {
            withAnimation(.easeInOut(duration: 0.25)) { showStartPage = true }
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.06, blue: 0.11), Color(red: 0.10, green: 0.08, blue: 0.16)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                ToolbarView(
                    store: store,
                    showStartPage: showStartPage,
                    onHome: { withAnimation(.easeInOut(duration: 0.25)) { showStartPage = true } },
                    onReload: { store.reload() },
                    onAddress: { editAddress(clearFirst: false) },
                    onAddBookmark: {
                        let url = store.currentURLString.isEmpty ? store.addressText : store.currentURLString
                        store.addBookmark(title: store.pageTitle, url: url)
                        flash("已加入书签")
                    },
                    onSettings: { showSettings = true },
                    onSearch: { editAddress(clearFirst: true) }
                )

                if store.isLoading {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Color.white.opacity(0.08)
                            Color.blue.frame(width: geo.size.width * 0.45)
                        }
                    }
                    .frame(height: 4)
                } else {
                    Color.clear.frame(height: 4)
                }

                ZStack {
                    DocumentView(store: store)
                        .opacity(showStartPage ? 0 : 1)
                        .allowsHitTesting(!showStartPage)
                        .disabled(showStartPage)

                    StartPageView(store: store, onOpen: openAddress, onMessage: flash, onSettings: { showSettings = true })
                        .opacity(showStartPage ? 1 : 0)
                        .allowsHitTesting(showStartPage)
                        .disabled(!showStartPage)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .disabled(showSettings || showKeyboard || (store.loadError != nil && !showStartPage))
            }
            // Block the entire underlying focus chain whenever an overlay is active.
            .disabled(showSettings || showKeyboard)
            .allowsHitTesting(!(showSettings || showKeyboard))

            if let err = store.loadError, !showStartPage {
                ErrorOverlay(
                    message: err,
                    onRetry: { store.reload() },
                    onHome: { withAnimation(.easeInOut(duration: 0.25)) { showStartPage = true } }
                )
                .focusSection()
                .zIndex(1)
            }

            if showSettings {
                SettingsView(store: store,
                             onProxyAddress: editProxy,
                             onMessage: flash,
                             onClose: { showSettings = false })
                    .transition(.opacity)
                    .disabled(showKeyboard)
                    .allowsHitTesting(!showKeyboard)
                    .focusSection()
                    .zIndex(2)
            }

            if showKeyboard {
                KeyboardView(
                    store: store,
                    title: keyboardTarget == .proxy ? "输入解析代理地址" : "输入网址或搜索词",
                    onDone: finishKeyboard,
                    onCancel: { showKeyboard = false }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .focusSection()
                .zIndex(3)
            }

            if let t = toast {
                VStack {
                    Spacer()
                    Text(t)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 30)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.88)))
                        .padding(.bottom, 36)
                }
                .allowsHitTesting(false)
            }
        }
        .onExitCommand { backAction() }
        .onPlayPauseCommand {
            if !showStartPage && !showKeyboard && !showSettings { store.reload() }
        }
    }
}

private struct ToolbarView: View {
    @ObservedObject var store: BrowserStore
    let showStartPage: Bool
    let onHome: () -> Void
    let onReload: () -> Void
    let onAddress: () -> Void
    let onAddBookmark: () -> Void
    let onSettings: () -> Void
    let onSearch: () -> Void

    private func iconButton(system: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        TVButton(action: action, baseFill: Color.white.opacity(0.08)) {
            Image(systemName: system)
                .font(.system(size: 28, weight: .medium))
                .foregroundColor(enabled ? .white : .white.opacity(0.28))
        }
        .frame(width: 76, height: 64)
        .disabled(!enabled)
    }

    var body: some View {
        HStack(spacing: 24) {
            iconButton(system: "house.fill", action: onHome)
            iconButton(system: "chevron.left", enabled: store.canGoBack && !showStartPage) { store.goBack() }
            iconButton(system: "chevron.right", enabled: store.canGoForward && !showStartPage) { store.goForward() }
            iconButton(system: "arrow.clockwise", enabled: !showStartPage, action: onReload)

            TVButton(action: onAddress, baseFill: Color.white.opacity(0.10)) {
                HStack(spacing: 14) {
                    Image(systemName: "globe")
                        .font(.system(size: 22))
                        .foregroundColor(.blue)
                    Text(store.currentURLString.isEmpty ? "输入网址或搜索词" : store.currentURLString)
                        .font(.system(size: 22))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "keyboard")
                        .font(.system(size: 20))
                        .foregroundColor(.white.opacity(0.7))
                }
                .padding(.horizontal, 14)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .focusSection()

            iconButton(system: "bookmark.badge.plus", enabled: !showStartPage, action: onAddBookmark)
            iconButton(system: "gearshape", action: onSettings)
            iconButton(system: "magnifyingglass", action: onSearch)
        }
        .padding(.horizontal, 44)
        .padding(.vertical, 16)
        .background(Color.black.opacity(0.55))
    }
}

private struct StartPageView: View {
    @ObservedObject var store: BrowserStore
    let onOpen: (String) -> Void
    let onMessage: (String) -> Void
    let onSettings: () -> Void
    @State private var editing = false

    private let columns = [GridItem(.adaptive(minimum: 320), spacing: 24)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                HStack(spacing: 24) {
                    Text("ZCH Browser")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    TVButton(action: { editing.toggle() }, baseFill: Color.white.opacity(0.08)) {
                        Text(editing ? "完成管理" : "管理书签")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .frame(width: 190, height: 56)
                    TVButton(action: onSettings, baseFill: Color.white.opacity(0.08)) {
                        HStack(spacing: 10) {
                            Image(systemName: "gearshape")
                            Text("设置").font(.system(size: 20))
                        }
                        .foregroundColor(.white)
                    }
                    .frame(width: 150, height: 56)
                }

                VStack(alignment: .leading, spacing: 18) {
                    Text("常用网站")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                    LazyVGrid(columns: columns, spacing: 24) {
                        ForEach(store.bookmarks) { item in
                            HStack(spacing: 12) {
                                TVButton(action: { onOpen(item.url) }, baseFill: Color.white.opacity(0.09)) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(item.title)
                                            .font(.system(size: 24, weight: .semibold))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text(item.url)
                                            .font(.system(size: 16))
                                            .foregroundColor(.white.opacity(0.55))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 8)
                                }
                                .frame(height: 96)
                                if editing {
                                    TVButton(action: { store.removeBookmark(item) },
                                             baseFill: Color.red.opacity(0.28), accent: .red) {
                                        Image(systemName: "trash")
                                            .font(.system(size: 24))
                                            .foregroundColor(.white)
                                    }
                                    .frame(width: 76, height: 96)
                                }
                            }
                        }
                    }
                }
                .focusSection()

                if !store.history.isEmpty {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 20) {
                            Text("最近访问")
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundColor(.white.opacity(0.9))
                            Spacer()
                            TVButton(action: { store.clearHistory(); onMessage("已清空历史") },
                                     baseFill: Color.white.opacity(0.06)) {
                                Text("清空历史")
                                    .font(.system(size: 18))
                                    .foregroundColor(.white.opacity(0.75))
                            }
                            .frame(width: 150, height: 48)
                        }
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(store.history.prefix(12)) { item in
                                TVButton(action: { onOpen(item.url) }, baseFill: Color.white.opacity(0.06)) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(item.title)
                                            .font(.system(size: 20, weight: .medium))
                                            .foregroundColor(.white.opacity(0.9))
                                            .lineLimit(1)
                                        Text(item.url)
                                            .font(.system(size: 15))
                                            .foregroundColor(.white.opacity(0.45))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 8)
                                }
                                .frame(height: 84)
                            }
                        }
                    }
                    .focusSection()
                }

                Text("遥控器：方向键移动 · 确认键打开 · 菜单键返回 · 播放/暂停键刷新网页")
                    .font(.system(size: 18))
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 48)
            .padding(.top, 28)
        }
    }
}

private struct SettingsView: View {
    @ObservedObject var store: BrowserStore
    let onProxyAddress: () -> Void
    let onMessage: (String) -> Void
    let onClose: () -> Void
    @FocusState private var firstItemFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack {
                Text("设置")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                TVButton(action: onClose, baseFill: Color.white.opacity(0.10)) {
                    Text("返回（菜单键）").font(.system(size: 20)).foregroundColor(.white)
                }
                .frame(width: 240, height: 58)
            }

            HStack(spacing: 24) {
                TVButton(action: { store.toggleMode(); onMessage(store.desktopMode ? "桌面版网页" : "移动版网页") },
                         baseFill: Color.white.opacity(0.10)) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("网页模式").font(.system(size: 22, weight: .semibold)).foregroundColor(.white)
                        Text(store.desktopMode ? "桌面版（当前）" : "移动版（当前）")
                            .font(.system(size: 17)).foregroundColor(.white.opacity(0.65))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: 420, height: 92)
                .focused($firstItemFocused)

                TVButton(action: { store.setProxy(!store.useProxy); onMessage(store.useProxy ? "已开启解析代理" : "已切换为直连解析") },
                         baseFill: Color.white.opacity(0.10)) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("电脑解析代理").font(.system(size: 22, weight: .semibold)).foregroundColor(.white)
                        Text(store.useProxy ? "开启（当前）" : "关闭（当前）")
                            .font(.system(size: 17)).foregroundColor(.white.opacity(0.65))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: 420, height: 92)
            }

            TVButton(action: onProxyAddress, baseFill: Color.white.opacity(0.08)) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("代理地址").font(.system(size: 22, weight: .semibold)).foregroundColor(.white)
                    Text(store.proxyBase).font(.system(size: 18)).foregroundColor(.white.opacity(0.65))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: 864, height: 92)

            VStack(alignment: .leading, spacing: 12) {
                Text("说明")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white)
                Text("tvOS 不向第三方应用开放 WebKit 内核，本浏览器直接获取网页并原生解析正文、图片、链接与视频直链。若遇到脚本生成的页面，可在电脑上运行 browser_server.py 并开启解析代理，以获得更完整的正文与链接。")
                    .font(.system(size: 18))
                    .foregroundColor(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
                Text("遥控器：方向键移动 · 确认键选择 · 菜单键返回上一级 · 播放/暂停键刷新页面")
                    .font(.system(size: 18))
                    .foregroundColor(.white.opacity(0.5))
            }
            .frame(maxWidth: 1100, alignment: .leading)
        }
        .padding(56)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.96).ignoresSafeArea())
        .onAppear { firstItemFocused = true }
        .onExitCommand { onClose() }
    }
}

private struct ErrorOverlay: View {
    let message: String
    let onRetry: () -> Void
    let onHome: () -> Void

    var body: some View {
        VStack(spacing: 28) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 56))
                .foregroundColor(.orange)
            Text("网页加载失败")
                .font(.system(size: 34, weight: .bold))
                .foregroundColor(.white)
            Text(message)
                .font(.system(size: 20))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .frame(maxWidth: 900)

            HStack(spacing: 24) {
                TVButton(action: onRetry, baseFill: Color.blue.opacity(0.35)) {
                    Text("重试").font(.system(size: 24, weight: .semibold)).foregroundColor(.white)
                }
                .frame(width: 180, height: 68)

                TVButton(action: onHome, baseFill: Color.white.opacity(0.10)) {
                    Text("回到主页").font(.system(size: 22)).foregroundColor(.white)
                }
                .frame(width: 200, height: 68)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.88))
    }
}
