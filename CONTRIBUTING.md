# Contributing to Mac Telemetry

The active project is the Swift app under `native/`. For a new Mac model, a [hardware report](https://github.com/designmlm/macos-mqtt-telemetry/issues/new?template=hardware-report.md) is useful even if every reading works. See the [compatibility matrix](native/Compatibility.md) for tested configurations.

## Report a problem

For ordinary bugs, open an issue with the app version, macOS version, model identifier, steps to reproduce, expected result and actual result. Check whether the reading appears locally before testing MQTT. Remove personal identifiers, volume names and broker details from screenshots and logs. [Report security issues privately](SECURITY.md).

## Change the Swift app

1. Start a branch from main. Follow the [build and test guide](native/Verification.md) on an Intel Mac.
2. Keep the patch focused and add tests for changed behavior. Use synthetic data or sanitized fixtures. Run MQTT checks against the disposable loopback broker.
3. In the pull request, describe the user impact, tests run and any untested hardware. Flag changes to MQTT topics, discovery IDs or saved preferences. Include a redacted screenshot for UI changes.

The Python v0.2.0 collector is archived. Open an issue describing a specific request before proposing changes to it.
