#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
app='G700 Receiver Setup.app'
mkdir -p "$app/Contents/MacOS"
cp G700ReceiverSetup/Info.plist "$app/Contents/Info.plist"
xcrun swiftc -module-cache-path /private/tmp/g700-receiver-build-cache -framework Cocoa -framework IOKit G700ReceiverSetup/ReadProfile.swift G700ReceiverSetup/Setup.swift -o "$app/Contents/MacOS/G700ReceiverSetup"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
