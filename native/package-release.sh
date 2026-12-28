#!/bin/bash
set -euo pipefail
trap 'echo "Release check failed at line $LINENO: $BASH_COMMAND" >&2' ERR
cd "$(dirname "$0")"
version=$(sed -n 's|.*<key>CFBundleShortVersionString</key><string>\([^<]*\)</string>.*|\1|p' build-app.sh)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
if [[ "${GITHUB_REF_TYPE:-}" == tag && "$GITHUB_REF_NAME" != "v$version" ]]; then
    echo "Tag does not match app version $version" >&2
    exit 1
fi
app="Mac Telemetry $version.app"
out="$PWD/.build/release"
mkdir -p "$out"
plutil -lint "$app/Contents/Info.plist"
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "$version"
for binary in "$app/Contents/MacOS/TelemetryMenu" MacTelemetry CompatibilityReport; do
    test -x "$binary"
    arch=$(lipo -archs "$binary")
    minimum=$(otool -l "$binary" | awk '$1 == "minos" {print $2}')
    echo "$binary: architecture $arch, minimum macOS $minimum"
    test "$arch" = x86_64
    [[ "$minimum" =~ ^14[.]0([.]0)?$ ]]
done
codesign --verify --strict "$app"
codesign --verify --strict CompatibilityReport
ditto -c -k --norsrc --keepParent "$app" "$out/Mac-Telemetry-v$version-Intel.zip"
zip -q -j - MacTelemetry CompatibilityReport > "$out/Telemetry-Tools-v$version-Intel.zip"
cd "$out"
archives=("Mac-Telemetry-v$version-Intel.zip" "Telemetry-Tools-v$version-Intel.zip")
for file in "${archives[@]}"; do unzip -tq "$file"; done
shasum -a 256 "${archives[@]}" > SHA256SUMS
shasum -a 256 -c SHA256SUMS
