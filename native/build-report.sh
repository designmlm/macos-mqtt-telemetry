#!/bin/bash
set -eu
export MACOSX_DEPLOYMENT_TARGET=14.0
cd "$(dirname "$0")"
build="${1:-$PWD/.build/native}"
swiftc -target x86_64-apple-macosx14.0 -O -parse-as-library -swift-version 5 -package-name MacTelemetry -module-cache-path "${CACHE:-$build/modules}" -I "$build" -L "$build" -lTelemetryCore -lIOReport -I Sources/AppleCounters/include Tests/Compatibility/report.swift -o CompatibilityReport
codesign --force --sign - CompatibilityReport
