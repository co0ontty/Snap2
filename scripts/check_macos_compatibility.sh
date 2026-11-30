#!/bin/bash
# 无参数：双架构 API 检查 + 核对默认构建产物（若存在）。
# 带二进制路径：仅验证该产物，供 Makefile / DMG 构建调用。
set -euo pipefail
cd "$(dirname "$0")/.."

MIN_MACOS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Resources/Info.plist)"
# 这是兼容性契约；不能因为 plist 被误调高而让检查也跟着放行。
[[ "$MIN_MACOS" == "12.3" ]] || { echo "最低系统必须保持 macOS 12.3" >&2; exit 1; }

if [[ $# -eq 0 ]]; then
    SDK="$(xcrun --sdk macosx --show-sdk-path)"
    SWIFTC="$(xcrun --find swiftc)"
    XCODE_SDK="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
    if [[ "$SWIFTC" == *Xcode.app* && "$SDK" == *CommandLineTools* && -d "$XCODE_SDK" ]]; then
        SDK="$XCODE_SDK"
    fi
    sources=()
    while IFS= read -r file; do sources+=("$file"); done < <(find Sources -name '*.swift' | sort)
    for arch in arm64 x86_64; do
        echo "检查 ${arch} / macOS ${MIN_MACOS} API 可用性..."
        "$SWIFTC" -typecheck -target "${arch}-apple-macosx${MIN_MACOS}" \
            -sdk "$SDK" -swift-version 5 "${sources[@]}"
    done
    binary="build_output/Snap2"
    if [[ ! -f "$binary" ]]; then
        echo "API 检查通过；尚无默认构建产物，跳过 Mach-O 检查。"
        exit 0
    fi
else
    binary="$1"
fi

[[ -f "$binary" ]] || { echo "找不到二进制: $binary" >&2; exit 1; }
for arch in $(lipo -archs "$binary"); do
    minos="$(xcrun vtool -arch "$arch" -show-build "$binary" | awk '$1 == "minos" { print $2 }')"
    [[ "$minos" == "$MIN_MACOS" ]] || {
        echo "${binary} (${arch}) 最低系统为 ${minos:-未知}，预期 ${MIN_MACOS}" >&2
        exit 1
    }
    echo "${binary} (${arch}): macOS ${minos} ✓"
done
