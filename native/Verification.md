# Build and test the Swift edition

Use an Intel Mac with macOS 14 or newer and a Swift 5.9 or newer toolchain with the macOS SDK. Start at the repository root. The release scripts target macOS 14 even when the build host is newer.

## Build locally

```sh
cd native
swift build
./build-app.sh
./build-report.sh
open "Mac Telemetry 0.5.8.app"
```

Swift Package Manager checks the package targets. The shell scripts produce the app bundle, `MacTelemetry` sampler and `CompatibilityReport` helper. The app reads available SMC sensors and uses the private IOReport interface for frequency. No third-party monitoring driver is bundled. MQTT publishing defaults to off unless enabled for launch in General.

## Run the same checks as GitHub

Stay in `native/` after building. The integration harness needs Python 3 and the Mosquitto broker and client tools on PATH. With Homebrew, run `brew install mosquitto` and add its bin and sbin directories to PATH. No running broker is required. CI uses [a checksum-pinned Mosquitto source build](Tools/ci-mosquitto.sh) with the runner’s CMake and OpenSSL 3. It builds only the broker and required tools in a temporary directory.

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
| Menu | Menu bar preferences, trend limits, wake refresh, MQTT startup errors, monitor state, intervals, one-second sampling, disconnected volumes, persistence and publishing defaults in an isolated preferences domain |
| Compatibility | 17 synthetic CPU profiles, five thread layouts and 34 sensor configurations. Local reports can also be replayed. |
| MQTT | The Swift client authenticates with a disposable loopback broker. A subscriber checks selected and complete payloads, unique discovery IDs, retained configurations and rejected credentials. |

The [Swift workflow](../.github/workflows/swift.yml) runs on pull requests, pushes to main, version tags and manual dispatch. The Intel macOS runner builds the package and executables, runs all four suites and packages the results. The [Python workflow](../.github/workflows/tests.yml) is manual-only for the archived collector. The Swift MQTT harness uses Python 3 independently of that collector.

## Release verification

The packaging script checks the app version against the tag on tag builds. It verifies architecture, minimum OS, bundle metadata, ad hoc signatures for the app and reporter, archive integrity and SHA-256 checksums. The resulting `.build/release/` folder holds the app ZIP, tools ZIP and `SHA256SUMS`. GitHub Actions retains the build artifact for 14 days. The tagged release carries the distribution copies.

To verify both downloaded ZIPs, put them beside `SHA256SUMS` and run `shasum -a 256 -c SHA256SUMS` in that directory. The ad hoc signatures do not establish developer identity. The build is not notarized.

## What still needs a real Mac

A hosted runner can compile SwiftUI and test the monitoring model. It does not exercise the interactive UI, establish sensor accuracy or prove Home Assistant created live entities. The [hardware matrix](Compatibility.md) distinguishes direct sampling on the 2018 MacBook Air from simulations. Check new models with local sampling first. Use a separate test broker and prefix for end-to-end testing.

## Maintainer distribution builds

The normal build and GitHub workflow produce ad hoc previews. For a future public release, build the app and reporter from the intended tag in a clean checkout. Use a Mac with a valid **Developer ID Application** certificate and private key. Configure a Keychain profile locally with `xcrun notarytool store-credentials`. Keep credentials out of Git and Actions logs.

From `native/`, set `SIGNING_IDENTITY` to the full certificate name and `NOTARY_PROFILE` to the saved profile name. Run `./notarize-release.sh`. This explicitly submits both signed archives to Apple. The script requires acceptance for both, staples the app, checks Gatekeeper and creates fresh checksums. The standalone command-line tools use online ticket lookup. See [Apple’s notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow).

Publish only the two ZIPs and SHA256SUMS from the distribution directory printed on success. The ordinary `.build/release/` archives remain ad hoc. Test a browser download on a separate Intel Mac, including first launch, login startup, sleep and wake, and discovery on a test Home Assistant instance before promoting a release.
