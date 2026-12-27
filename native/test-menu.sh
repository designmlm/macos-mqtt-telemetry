#!/bin/bash
set -eu
export MACOSX_DEPLOYMENT_TARGET=14.0
cd "$(dirname "$0")"
build="${1:-$PWD/.build/native}"
swiftc -swift-version 5 -package-name MacTelemetry -module-cache-path "${CACHE:-$build/modules}" -I "$build" -L "$build" -lTelemetryCore -lIOReport -I Sources/AppleCounters/include Sources/TelemetryMenu/{Monitor,MQTT,Publisher}.swift Tests/MenuChecks/Run.swift -o "$build/MenuChecks"
"$build/MenuChecks"
