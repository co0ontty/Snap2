#!/bin/bash
# 默认验证坐标；--live 额外验证每块显示器的真实裁切像素，不请求录屏权限。
set -euo pipefail
cd "$(dirname "$0")/.."

SDK="$(xcrun --sdk macosx --show-sdk-path)"
MIN_MACOS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Resources/Info.plist)"
temp_dir="$(mktemp -d)"
trap 'rm -rf "$temp_dir"' EXIT
xcrun swiftc -target "$(uname -m)-apple-macosx${MIN_MACOS}" -sdk "$SDK" -swift-version 5 \
    Sources/Snap2/Capture/DisplayCaptureRegion.swift \
    Sources/Snap2/Capture/ScreenImageCapture.swift \
    Tests/Capture/DisplayCaptureRegionTests.swift \
    -o "$temp_dir/DisplayCaptureRegionTests"
"$temp_dir/DisplayCaptureRegionTests" "$@"
