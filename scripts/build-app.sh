#!/bin/bash
# Builds "Claude Switch.app" into ./dist (release build, ad-hoc signed).
# With --install, also copies it to /Applications (replacing an older copy).
set -e
cd "$(dirname "$0")/.."

# Optimized for size; this app is too small for speed to matter.
FLAGS=(-c release -Xswiftc -Osize)
swift build "${FLAGS[@]}"
BIN="$(swift build "${FLAGS[@]}" --show-bin-path)/ClaudeSwitch"
APP="dist/Claude Switch.app"
VERSION="${VERSION:-0.1.0}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ClaudeSwitch"
# Remove debugging information (about 60% of the file). The full symbols are
# kept next to the app as a .dSYM, for reading crash reports.
strip -x "$APP/Contents/MacOS/ClaudeSwitch"
rm -rf "dist/ClaudeSwitch.dSYM"
[ -d "$BIN.dSYM" ] && cp -R "$BIN.dSYM" "dist/ClaudeSwitch.dSYM"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Claude Switch</string>
  <key>CFBundleDisplayName</key><string>Claude Switch</string>
  <key>CFBundleIdentifier</key><string>io.github.claudeswitch</string>
  <key>CFBundleExecutable</key><string>ClaudeSwitch</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "built $APP"

if [ "${1:-}" = "--install" ]; then
  pkill -x ClaudeSwitch || true
  rm -rf "/Applications/Claude Switch.app"
  cp -R "$APP" "/Applications/Claude Switch.app"
  echo "installed /Applications/Claude Switch.app"
fi
