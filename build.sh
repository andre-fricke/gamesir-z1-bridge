#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
APP="$PWD/GameSir Z1 Bridge.app"
mkdir -p "$APP/Contents/MacOS"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>GameSirZ1Probe</string>
<key>CFBundleIdentifier</key><string>local.gamesir.z1.probe</string>
<key>CFBundleName</key><string>GameSir Z1 Bridge</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>4</string>
<key>CFBundleShortVersionString</key><string>0.4</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSBluetoothAlwaysUsageDescription</key><string>Die Bridge empfängt Tastatur- und USB-Mauseingaben deines GameSir Z1 über Bluetooth.</string>
</dict></plist>
PLIST
xcrun swiftc -swift-version 5 -module-cache-path /private/tmp/gamesir-z1-swift-cache -framework Cocoa -framework CoreBluetooth Probe.swift Keyboard.swift Mouse.swift G700.swift AutoStart.swift -o "$APP/Contents/MacOS/GameSirZ1Probe"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "$APP"
