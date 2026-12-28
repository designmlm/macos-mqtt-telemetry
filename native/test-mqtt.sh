#!/bin/bash
set -eu
export MACOSX_DEPLOYMENT_TARGET=14.0
cd "$(dirname "$0")"
build="${1:-$PWD/.build/native}"
export PATH="$PATH:/usr/local/sbin:/usr/local/bin"
swiftc -swift-version 5 -package-name MacTelemetry -module-cache-path "${CACHE:-$build/modules}" -I "$build" -L "$build" -lTelemetryCore -lIOReport -I Sources/AppleCounters/include Sources/TelemetryMenu/MQTT.swift Tests/MQTT/Run.swift -o "$build/MQTTChecks"
python3 Tests/MQTT/verify.py "$build/MQTTChecks"
