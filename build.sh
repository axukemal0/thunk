#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
BIN=.build/release/Thunk
APP=Thunk.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Thunk"
strip -S -x "$APP/Contents/MacOS/Thunk" 2>/dev/null

SET=.build/Thunk.iconset
mkdir -p "$SET"
"$BIN" --write-icon .build/icon.png
for s in 16 32 128 256 512; do
  sips -z $s $s .build/icon.png --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) .build/icon.png --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o "$APP/Contents/Resources/Thunk.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.thunk</string>
  <key>CFBundleName</key><string>Thunk</string>
  <key>CFBundleExecutable</key><string>Thunk</string>
  <key>CFBundleIconFile</key><string>Thunk</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.1</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>CFBundleDevelopmentRegion</key><string>tr</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Seçtiğin komutlar başka uygulamaları kontrol edebilir.</string>
</dict></plist>
PLIST

ID="${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID/ {print $2; exit}')}"
codesign --force --sign "${ID:--}" "$APP"
echo "$PWD/$APP"
