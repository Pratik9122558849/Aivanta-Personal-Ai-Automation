#!/bin/bash
# Builds "Aivanta.app" and installs it in /Applications.
# Signed with the Apple Development identity, so macOS keeps the
# Accessibility, Screen Recording and Microphone permissions across rebuilds.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-1.0.0}"
if [ "${UNIVERSAL:-0}" = "1" ]; then
  swift build -c release --arch arm64 --arch x86_64
  BIN=".build/apple/Products/Release/Aivanta"
else
  swift build -c release
  BIN=".build/release/Aivanta"
fi
APP="build/Aivanta.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/Aivanta"
PRODUCTS_DIR="$(dirname "$BIN")"
cp -R "$PRODUCTS_DIR/Aivanta_Aivanta.bundle" "$APP/Contents/Resources/Aivanta_Aivanta.bundle"
cp -R "$PRODUCTS_DIR/Lottie.framework" "$APP/Contents/Frameworks/Lottie.framework"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/Aivanta"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/icon1024.png "$APP/Contents/Resources/AivantaLogo.png"
cp Resources/NovaAnimation.svg "$APP/Contents/Resources/NovaAnimation.svg"
# Picture characters (optional): Resources/skins/<name>.png + .json
if [ -d Resources/skins ]; then cp -R Resources/skins "$APP/Contents/Resources/skins"; fi
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.aivanta.desktop</string>
  <key>CFBundleName</key><string>Aivanta</string>
  <key>CFBundleDisplayName</key><string>Aivanta</string>
  <key>CFBundleExecutable</key><string>Aivanta</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$(date +%Y%m%d%H%M)</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSMicrophoneUsageDescription</key><string>Aivanta listens while you talk to it, so it can do what you ask.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>Aivanta uses on-device speech recognition to detect your chosen wake phrase.</string>
</dict></plist>
PLIST
IDENTITY="${SIGN_IDENTITY:-Apple Development}"
codesign --force --sign "$IDENTITY" --timestamp=none "$APP"
codesign --verify "$APP"
if [ "${NO_INSTALL:-0}" = "1" ]; then echo "Built $APP ($VERSION)"; exit 0; fi
pkill -x Aivanta 2>/dev/null || true
sleep 0.5
rm -rf "/Applications/Aivanta.app"
ditto "$APP" "/Applications/Aivanta.app"
echo "Installed /Applications/Aivanta.app ($VERSION)"
