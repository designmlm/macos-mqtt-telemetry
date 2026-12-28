#!/bin/bash
# Explicit local release step. Never invoked by CI or ordinary builds.
set -euo pipefail
cd "$(dirname "$0")"
: "${SIGNING_IDENTITY:?Set SIGNING_IDENTITY to the full Developer ID Application certificate name}"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to the notarytool Keychain profile name}"
[[ "$SIGNING_IDENTITY" == "Developer ID Application: "* ]] || exit 1
security find-identity -v -p codesigning | grep -F "\"$SIGNING_IDENTITY\"" >/dev/null || {
    echo 'Developer ID Application identity unavailable.' >&2
    exit 1
}
./package-release.sh
stage=$(mktemp -d "$PWD/.build/distribution.XXXXXXXX")
cd "$stage"
read -r _ appzip < ../release/SHA256SUMS
read -r _ toolszip < <(tail -1 ../release/SHA256SUMS)
ditto -x -k "../release/$appzip" .
ditto -x -k "../release/$toolszip" .
apps=(*.app)
[[ ${#apps[@]} == 1 && -d "${apps[0]}" ]]
app=${apps[0]}
for item in "$app" MacTelemetry CompatibilityReport; do
    codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$item"
    codesign --verify --strict "$item"
done
ditto -c -k --keepParent "$app" "$appzip"
zip -q "$toolszip" MacTelemetry CompatibilityReport
for archive in "$appzip" "$toolszip"; do
    result="$archive.json"
    xcrun notarytool submit "$archive" --keychain-profile "$NOTARY_PROFILE" \
        --wait --output-format json > "$result"
    plutil -extract id raw "$result"
    test "$(plutil -extract status raw "$result")" = Accepted
done
xcrun stapler staple "$app"
xcrun stapler validate "$app"
codesign --verify --strict "$app"
spctl --assess --type execute --verbose "$app"
mkdir release
ditto -c -k --keepParent "$app" "release/$appzip"
mv "$toolszip" release/
cd release
for archive in "$appzip" "$toolszip"; do unzip -tq "$archive"; done
shasum -a 256 "$appzip" "$toolszip" > SHA256SUMS
shasum -a 256 -c SHA256SUMS
echo "Verified distribution archives: $PWD"
