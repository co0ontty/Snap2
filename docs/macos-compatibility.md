# macOS 向下兼容交付记录

## 决策与修改

- 原需求：兼容 macOS 13.7.8；后续要求：无特殊需要时尽可能向下兼容。
- 最终部署下限 **macOS 12.3**，覆盖 13.7.8。依据：现有核心截图兜底和区域录屏均使用 ScreenCaptureKit，其 `SCStream` / `SCContentFilter` 从 12.3 可用。没有为追求更低数字引入另一套未经验证的录屏后端，也未声明支持更低系统。
- SwiftPM、Info.plist、Makefile、DMG 双架构构建统一版本；后两者从 plist 读取部署版本。CI 检查双架构 API 可用性，构建后检查每个 Mach-O slice 的 minos，避免只改安装门槛。
- macOS 14+ 保留 `SCScreenshotManager`；12.3–13.x 使用短生命周期 `SCStream` 获取首个完整画面。复用过滤器、尺寸及 BGRA/P3 配置；具备超时、任务取消、串行单次完成保护和迟到启动后的停止清理。
- 系统音频仅在 macOS 13+ 启用。12.3–12.x 的录屏正常输出视频，不创建收不到数据的音频轨，也不注册音频输出。
- `SMAppService` 仅在 macOS 13+ 调用。12.x 的应用内自启动开关禁用并说明系统版本与手动添加登录项的方法；不额外安装后台 agent，不引入 Automation 权限。
- 权限面板 URL 按系统版本选择新版系统设置或旧版系统偏好设置。授权引导动效在 12.3–13.x 使用主线程 Timer，14+ 保留 display link；统一停止路径，减弱动态效果时跳过位置/缩放动画。
- 更新设置页与 README 的系统要求和功能差异。

## 工作区与交付

开始时 `git status --short` 为空。根目录原有 `Snap2.app`、`Snap2.dmg` 保留，没有覆盖、安装或启动；没有提交、推送或发布。中途以 13.0 为下限生成的 `build_output/macos13/` 为历史验证产物，后续要求已由下面的 12.3 包替代。

最终本地验收产物（通用架构、ad-hoc 签名、未公证）：

- `build_output/compatibility/Snap2.app`
- `build_output/compatibility/Snap2-universal.dmg`
- `build_output/compatibility/Snap2-universal.zip`

SHA-256：

- DMG：`d7008eb5c8e9d48a3ca845819930978a64b36c495f5381288fa7b90d73a2b272`
- ZIP：`c7c5981d5a40f4b60b266965a07a0e51c1265dac6afef20212d2e81bf2aa2d66`

验收包不是正式自签名更新包。将其覆盖到正式签名的安装上可能需要重新授予 TCC 权限。

## 已验证

环境：macOS 27.0.1 / Xcode 27.0，**不是旧系统实机验证**。

| 验证 | 结果 |
| --- | --- |
| `scripts/check_macos_compatibility.sh` | arm64、x86_64 在 12.3 部署目标下 API typecheck 通过，无编译警告 |
| `make build` | arm64 Release 编译、链接通过；minos = 12.3 |
| `make build ARCH=x86_64 BUILD_DIR=build_output/compat-x86_64` | Intel Release 编译、链接通过；minos = 12.3 |
| `swift build -c release` | 通过；SwiftPM 产物 minos = 12.3 |
| 本地通用 `.app` | x86_64 + arm64，两 slice minos = 12.3；Info.plist = 12.3；strict 签名验证通过 |
| 通用 DMG | HFS+ / UDZO；`hdiutil verify` 通过 |
| DMG 挂载后与 ZIP 解压后检查 | 两架构、最低系统、签名通过；包内二进制与构建产物逐字节一致，检查后已卸载 DMG |
| `bash -n` / `plutil -lint` / `git diff --check` | 通过 |
| `scripts/test_screen_capture.sh` | 测试程序编译通过；无屏幕录制权限，按设计跳过并退出 77，未请求权限 |

新增真实捕获冒烟在已有权限的宿主上可强制执行旧系统 SCStream 路径，连续三次启动/停止，检查像素尺寸与 P3 色彩空间，再检查默认系统分支；不保存屏幕内容。无权限的跳过不算捕获测试通过。

## 剩余（待安排）

1. **macOS 12.3 / 13.7.8 实机验收未完成**：本机运行 27.0.1，且捕获测试宿主无屏幕录制权限。构建通过不能证明旧系统运行行为。需在对应旧系统安装验收包，验证启动、首次权限、权限引导的展示/返回/关闭与减弱动态效果、快捷键截图、全部标注工具、复制/保存/钉图、区域录屏、停止与重复操作。12.x 应输出仅视频，13+ 应验证系统音频。还需验证 12.x 旧授权面板与登录项提示、13+ 原生自启动开关。真实捕获入口：`scripts/test_screen_capture.sh`；覆盖 Retina/P3、自身窗口过滤。影响端到端兼容结论。

## W-88 后续修复

多屏 `sourceRect` 偏移已修复。区域录屏与现场截图兜底均使用所选显示器左上角为原点的局部坐标。`scripts/test_display_capture_region.sh --live` 在本机双屏对视频帧与截图兜底分别做了四角像素验证；旧版 macOS 实机验证仍未完成。
