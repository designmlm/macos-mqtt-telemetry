#!/bin/bash
set -eu
cd "$(dirname "$0")"
build="${1:-$PWD/.build/native}"
swiftc -O -parse-as-library -swift-version 5 -package-name MacTelemetry -module-cache-path "${CACHE:-$build/modules}" -I "$build" -L "$build" -lTelemetryCore -lIOReport -I Sources/AppleCounters/include Tests/Compatibility/report.swift -o CompatibilityReport
codesign --force --sign - CompatibilityReport
