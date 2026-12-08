#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

if ! xcode-select -p >/dev/null 2>&1; then
  echo "未检测到 Xcode 命令行工具，请先运行：xcode-select --install" >&2
  exit 1
fi

echo "==> swift build -c release"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)"
APP="dist/浮译.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/icon.icns "$APP/Contents/Resources/icon.icns"
cp "$BIN_PATH/FloatTranslateMac" "$APP/Contents/MacOS/FloatTranslateMac"

echo "==> codesign (ad-hoc)"
codesign --force --sign - "$APP"

echo "构建完成：$(pwd)/$APP"
