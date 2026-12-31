#!/bin/bash
set -eu
export MACOSX_DEPLOYMENT_TARGET=14.0
cd "$(dirname "$0")"
out="${1:-$PWD}"
build="${2:-$PWD/.build/native}"
mkdir -p "$build"
app="$out/Mac Telemetry 0.5.7.app"
mkdir -p "$app/Contents/MacOS"
flags=(-target x86_64-apple-macosx14.0 -O -swift-version 5 -package-name MacTelemetry -module-cache-path "${CACHE:-$build/modules}")
./build-core.sh "$build"
cp "$build/MacTelemetry" "$out/MacTelemetry"
swiftc "${flags[@]}" -I "$build" -L "$build" -lTelemetryCore -lIOReport -I Sources/AppleCounters/include Sources/TelemetryMenu/*.swift -o "$app/Contents/MacOS/TelemetryMenu"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIconFile</key><string>Telemetry.icns</string>
<key>CFBundleName</key><string>Mac Telemetry 0.5.7</string>
<key>CFBundleExecutable</key><string>TelemetryMenu</string>
<key>CFBundleIdentifier</key><string>local.michel.MacTelemetry.Volumes</string>
<key>CFBundleShortVersionString</key><string>0.5.7</string>
<key>CFBundleVersion</key><string>12</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
mkdir -p "$app/Contents/Resources"
cp Tools/Telemetry.icns "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
