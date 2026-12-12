# PhigrosPEZPlayer for iOS

PhigrosPEZPlayer 的 iOS 版：一个 WKWebView 壳，把游戏资源（`www/`）以
`http://127.0.0.1:<port>/` 的形式提供，因此 `fetch` / `localStorage` / `WebAudio` /
`<video>` 的 Range 请求都和在网页上一样正常工作。

## 为什么不用 file://

`file://` 下 `fetch` 会被同源策略拦掉（和 Android 版、Electron 版遇到的是同一个问题），
页面会退回 `<audio>` 兜底、丢掉 WebAudio 精确时钟。所以这里用固定端口的本地 HTTP 服务，
端口固定是为了让 `localStorage` 的 origin 保持稳定，存档不会因为端口变化而丢失。

## 构建

GitHub Actions 在 macOS 机器上编译，产物是**未签名**的 `.ipa`：

- `.github/workflows/build.yml` 触发条件：push 到 `main` 或手动 `workflow_dispatch`
- 产物同时上传为 artifact，并推送到 `dist` 分支便于直接下载

## 签名与安装（Windows + Sideloadly）

iOS 的应用必须由你自己的 Apple ID 签名，证书绑定你的账号和设备 UDID，
不存在"附带签名文件"的做法。

1. 在 Windows 安装 [Sideloadly](https://sideloadly.io/)（免费）
2. 用数据线连接 iPhone，信任这台电脑
3. 把 `.ipa` 拖进 Sideloadly，Apple ID 填你自己的
4. 点 Start，输入 Apple ID 密码（用于生成签名证书，不会上传到别处）
5. 首次安装后，到 iPhone 的 设置 → 通用 → VPN 与设备管理，信任你的开发者证书

**限制**：免费 Apple ID 签名的应用 7 天后失效，重新用 Sideloadly 签一次即可（存档保留）。
付费 Apple 开发者账号（$99/年）签出来是 1 年有效。

## 资源注入

`index.html` 有 118MB，超过 GitHub 单文件 100MB 的限制，所以仓库里只放壳工程。
构建出 `.ipa` 后，把 `index.html` + `Music/` + `Secret/` 放进
`Payload/PhigrosPEZPlayer.app/www/` 再重新打包即可。

## 目录结构

```
project.yml                 XcodeGen 工程定义
Sources/main.swift          AppDelegate + WKWebView + 本地 HTTP 服务
Resources/www/index.html    占位页（构建后被真实资源替换）
.github/workflows/build.yml  macOS 构建流程
```
