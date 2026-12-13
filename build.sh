#!/bin/bash
# Builds "build/Better than Scanify.app" (Apple Silicon + Intel) and a zip of it.
# Needs only the Xcode Command Line Tools:  xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"

NAME="Better than Scanify"
APP="build/$NAME.app"
MIN=13.0

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/tmp

universal() {  # universal <output> <swiftc args...>
    local out="$1"; shift
    swiftc -O -target "arm64-apple-macos$MIN" "$@" -o "build/tmp/arm64"
    swiftc -O -target "x86_64-apple-macos$MIN" "$@" -o "build/tmp/x86_64"
    lipo -create "build/tmp/arm64" "build/tmp/x86_64" -output "$out"
}

echo "compiling scanner..."
universal "$APP/Contents/Resources/scanner" Sources/Scanner/scanner.swift
echo "compiling app..."
universal "$APP/Contents/MacOS/BetterThanScanify" -parse-as-library Sources/App/App.swift Sources/App/Naming.swift
cp Resources/Info.plist "$APP/Contents/Info.plist"

echo "drawing icon..."
swift scripts/make_icon.swift build/tmp/AppIcon.iconset >/dev/null
iconutil -c icns build/tmp/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --deep --sign - "$APP"
rm -rf build/tmp
ditto -c -k --keepParent "$APP" "build/Better-than-Scanify.zip"
echo "built $APP and build/Better-than-Scanify.zip"
