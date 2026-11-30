#!/bin/bash
# 可选真实捕获冒烟；无屏幕录制权限时退出 77，不修改权限或用户设置。
set -euo pipefail
cd "$(dirname "$0")/.."
SDK="$(xcrun --sdk macosx --show-sdk-path)"
MIN_MACOS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Resources/Info.plist)"
mkdir -p build_output
xcrun swiftc -target "$(uname -m)-apple-macosx${MIN_MACOS}" -sdk "$SDK" -swift-version 5 \
    Sources/Snap2/Capture/ScreenImageCapture.swift Tests/Compatibility/ScreenImageCaptureSmoke.swift \
    -o build_output/ScreenImageCaptureSmoke
build_output/ScreenImageCaptureSmoke
