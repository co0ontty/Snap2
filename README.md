# Snap²

一款简洁、可爱的 macOS 截图与标注工具。命名灵感来自我家加菲猫"初二"——`²` 既是上标 2，也是初二的"二"。

> 区域截图 → 实时标注 → 一键复制 / 保存

## 功能

- 区域截图（默认快捷键 `Ctrl + Shift + A`，可在设置中自定义）
- 区域录屏（默认快捷键 `Ctrl + Shift + R`）
- 标注工具：箭头、矩形、椭圆、自由画、文字、高亮、马赛克
- 回车键：复制到剪贴板 或 保存到指定目录（可在设置中切换）
- 菜单栏常驻，开机自启动可选
- 纯 Swift + AppKit，无外部依赖

## 系统要求

- macOS 12.3 (Monterey) 或更高版本（包含 macOS 13.7.8）
- Apple Silicon 或 Intel

## 安装

从 [Releases](https://github.com/co0ontty/Snap2/releases) 下载对应你机器架构的 dmg，挂载后将 `Snap2.app` 拖入 `Applications`：

- Apple Silicon（M1/M2/...）：`Snap2-arm64.dmg`
- Intel：`Snap2-x86_64.dmg`

> 不确定自己的架构？打开「关于本机」，查看「芯片」一栏；或在终端跑 `uname -m`（`arm64` = Apple Silicon，`x86_64` = Intel）。
>
> 自动更新通道走的是 universal 版本的 `Snap2.zip`，跨架构通吃，所以更新不需要重新选架构。

### 首次启动：绕过「无法验证开发者」提示

由于尚未使用 Apple Developer ID 签名 + 公证，首次打开会出现「Apple 无法验证 Snap2 是否包含恶意软件」的安全提示。按以下步骤放行：

1. 双击 `Snap2.app` —— 系统会拦下并显示警告
2. 打开「系统设置 → 隐私与安全性」
3. 滚到底部找到「Snap2 已被阻止」一条，点击右侧的「仍要打开」
4. 在弹出的二次确认中再点「打开」

> macOS 15 (Sequoia) 起，旧的 Finder「右键 → 打开」绕过路径已经收紧，必须走「系统设置」一次。完成一次后，后续启动不会再提示。

### 屏幕录制权限

首次启动后，需要在「系统设置 → 隐私与安全性 → 屏幕录制」中勾选 Snap²。

> Release 已改用**自签名证书**签名。一次授予后，**后续版本升级不再要求重授权屏幕录制**（前提是用同一张证书签的版本之间互升）。
>
> 从更早的 ad-hoc 版本升级到自签版本时，仍会被 TCC 当成新 app，需要重授权一次。

## 从源码构建

```bash
# 仅构建二进制
make build

# 构建完整 .app（含图标）
make app

# 构建并打包为 DMG
./build_dmg.sh
```

构建依赖：支持 Swift 5.9 或更新版本的 Xcode Command Line Tools、Python 3 + Pillow（用于生成图标）。构建工具版本与运行系统要求独立，产物最低支持 macOS 12.3。

### 兼容性检查

```bash
# 双架构 API 可用性检查，并核对已有二进制的最低系统版本
scripts/check_macos_compatibility.sh

# 可选：宿主已有屏幕录制权限时，实测旧系统单帧捕获与默认分支
# 不保存屏幕内容；无权限时退出 77，不主动弹出授权请求
scripts/test_screen_capture.sh
```

以现有核心捕获引擎 ScreenCaptureKit 的最低版本 12.3 为兼容下限，不单为新系统的辅助能力提高门槛：

| 系统 | 截图、标注、区域录屏 | 系统音频 | 应用内自启动开关 |
| --- | --- | --- | --- |
| macOS 12.3–12.x | 支持；录屏仅视频 | 系统 API 不支持 | 在系统偏好设置 → 用户与群组 → 登录项中手动添加 |
| macOS 13+ | 支持 | 支持 | 支持 |

macOS 14+ 使用 `SCScreenshotManager`；12.3–13.x 使用 `SCStream` 的首个完整画面，保留自身窗口排除、Retina 分辨率和广色域配置。授权引导按系统版本打开新版系统设置或旧版系统偏好设置；动效在 12.3–13.x 使用主线程 Timer，14+ 使用 display link；减弱动态效果时不做位置/缩放动画。

更低系统缺少当前核心录屏引擎，需要独立的捕获后端，不作未经验证的支持声明。

编译检查不代替旧系统实测。在 macOS 12.3 与 13.7.8 上还需验证首次授权、快捷键截图、标注/复制/保存/钉图、区域录屏及对应系统的音频行为；多显示器需分别检查。当前验证记录与待验收项见 [`docs/macos-compatibility.md`](docs/macos-compatibility.md)。

## 发布流程

打 tag 即触发 GitHub Actions 自动构建并发布到 Release：

```bash
git tag v1.0.0
git push origin v1.0.0
```

CI 会从仓库 secrets 读取 `SELF_SIGN_P12_BASE64` / `SELF_SIGN_P12_PASSWORD` / `SELF_SIGN_IDENTITY` 来用自签证书出包；未配置 secrets 时自动回退到 ad-hoc。配置方法见 [`docs/self-signing.md`](docs/self-signing.md)。

## 许可

MIT
