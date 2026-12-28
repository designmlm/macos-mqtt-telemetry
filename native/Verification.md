# Build and test the Swift edition

Use an Intel Mac with macOS 14 or newer and a Swift 5.9 or newer toolchain with the macOS SDK. Start at the repository root. The release scripts target macOS 14 even when the build host is newer.

## Build locally

```sh
cd native
swift build
./build-app.sh
./build-report.sh
open "Mac Telemetry 0.5.4.app"
```

Swift Package Manager checks the package targets. The shell scripts produce the app bundle, `MacTelemetry` sampler and `CompatibilityReport` helper. The app reads available SMC sensors and uses the private IOReport interface for frequency. No third-party monitoring driver is bundled. MQTT publishing defaults to off unless enabled for launch in General.

## Run the same checks as GitHub

Stay in `native/` after building. The integration harness needs Python 3 and the Mosquitto broker and client tools on PATH. With Homebrew, run `brew install mosquitto` and add its bin and sbin directories to PATH. No running broker is required.

```sh
./test-core.sh
./test-menu.sh
./test-compatibility.sh
./test-mqtt.sh
./package-release.sh
```

| Suite | Coverage |
| --- | --- |
| Core | Counter arithmetic, invalid values, SMC decoding and a captured seven-key fixture |
| Menu | Monitor state, intervals, one-second sampling, disconnected volumes, persistence and publishing defaults in an isolated preferences domain |
| Compatibility | 17 synthetic CPU profiles, five thread layouts and 34 sensor configurations. Local reports can also be replayed. |
| MQTT | The Swift client authenticates with a disposable loopback broker. A subscriber checks selected and complete payloads, unique discovery IDs, retained configurations and rejected credentials. |

The [Swift workflow](../.github/workflows/swift.yml) runs on pull requests, pushes to main, version tags and manual dispatch. The Intel macOS runner builds the package and executables, runs all four suites and packages the results. The [Python workflow](../.github/workflows/tests.yml) covers the maintenance edition separately on Linux and Intel macOS.

## Release verification

The packaging script checks the app version against the tag on tag builds. It verifies architecture, minimum OS, bundle metadata, ad hoc signatures for the app and reporter, archive integrity and SHA-256 checksums. The resulting `.build/release/` folder holds the app ZIP, tools ZIP and `SHA256SUMS`. GitHub Actions retains the build artifact for 14 days. The tagged release carries the distribution copies.

To verify both downloaded ZIPs, put them beside `SHA256SUMS` and run `shasum -a 256 -c SHA256SUMS` in that directory. The ad hoc signatures do not establish developer identity. The build is not notarized.

## What still needs a real Mac

A hosted runner can compile SwiftUI and test the monitoring model. It does not exercise the interactive UI, establish sensor accuracy or prove Home Assistant created live entities. The [hardware matrix](Compatibility.md) distinguishes direct sampling on the 2018 MacBook Air from simulations. Check new models with local sampling first. Use a separate test broker and prefix for end-to-end testing.
