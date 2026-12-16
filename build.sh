#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mkdir -p build/FocusPetal.app/Contents/MacOS
cat > build/FocusPetal.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>FocusPetal</string>
<key>CFBundleIdentifier</key><string>app.focuspetal.desktop</string>
<key>CFBundleName</key><string>Focus</string>
<key>CFBundleDisplayName</key><string>Focus</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>10</string>
<key>CFBundleShortVersionString</key><string>1.9</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
xcrun --sdk macosx swiftc -O -swift-version 5 -target "$(uname -m)-apple-macosx14.0" TimerCore.swift FocusPetal.swift -o build/FocusPetal.app/Contents/MacOS/FocusPetal
xcrun --sdk macosx swiftc -swift-version 5 TimerCore.swift TimerTests.swift -o build/TimerTests
build/TimerTests
codesign --force --sign - build/FocusPetal.app
codesign --verify --strict build/FocusPetal.app
