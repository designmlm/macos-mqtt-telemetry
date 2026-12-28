#!/bin/bash
set -eu
export MACOSX_DEPLOYMENT_TARGET=14.0
cd "$(dirname "$0")"
build="${1:-$PWD/.build/native}"
mkdir -p "$build"
inc=Sources/AppleCounters/include
flags=(-target x86_64-apple-macosx14.0 -O -swift-version 5 -package-name MacTelemetry -module-cache-path "${CACHE:-$build/modules}" -I "$inc")
clang -target x86_64-apple-macosx14.0 -O2 -Wall -I "$inc" -c Sources/AppleCounters/Counters.c -o "$build/AppleCounters.o"
swiftc "${flags[@]}" -emit-module -emit-module-path "$build/TelemetryCore.swiftmodule" -emit-library -static -module-name TelemetryCore Sources/TelemetryCore/*.swift "$build/AppleCounters.o" -o "$build/libTelemetryCore.a"
swiftc "${flags[@]}" -I "$build" -L "$build" -lTelemetryCore -lIOReport Sources/MacTelemetry/main.swift -o "$build/MacTelemetry"
