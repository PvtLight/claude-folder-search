#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app='build/Claude Folder Search.app'
mkdir -p build/module-cache "$app/Contents/MacOS"
xcrun swiftc -swift-version 5 -O -warnings-as-errors \
  -module-cache-path "$PWD/build/module-cache" \
  -target arm64-apple-macosx14.0 \
  Sources/*.swift -o "$app/Contents/MacOS/FolderSearch" \
  -framework AppKit -framework SwiftUI -framework Carbon
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - --identifier local.kai.foldersearch "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/FolderSearch" --self-test
printf 'Built: %s/%s\n' "$PWD" "$app"
