#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="dist/Pood.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Pood "$APP/Contents/MacOS/Pood"
cp scripts/Info.plist "$APP/Contents/Info.plist"
cp assets/Pood.icns "$APP/Contents/Resources/Pood.icns"

codesign --force --sign - "$APP"
echo "สร้าง $APP เสร็จแล้ว"
