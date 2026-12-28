# macOS MQTT Telemetry

[![Swift build and tests](https://github.com/designmlm/macos-mqtt-telemetry/actions/workflows/swift.yml/badge.svg?branch=main)](https://github.com/designmlm/macos-mqtt-telemetry/actions/workflows/swift.yml)
[![Python maintenance](https://github.com/designmlm/macos-mqtt-telemetry/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/designmlm/macos-mqtt-telemetry/actions/workflows/tests.yml)

Monitor an Intel Mac from its menu bar and send selected readings to Home Assistant over MQTT. The Swift app runs locally with publishing off by default. It requires macOS 14 or newer and runs without Intel Power Gadget, Python or administrator privileges.

**[Download the Intel app](https://github.com/designmlm/macos-mqtt-telemetry/releases/download/v0.5.4/Mac-Telemetry-v0.5.4-Intel.zip)** · [v0.5.4 prerelease and checksums](https://github.com/designmlm/macos-mqtt-telemetry/releases/tag/v0.5.4) · [Changelog](CHANGELOG.md)

## Settings

Click the top-right gear or press **⌘,**. In **General**, set refresh intervals, select drives or enable **Open on startup** to launch the app at login. General changes apply immediately. If macOS requests approval, follow the link to Login Items.

**Start monitoring automatically** and **Enable MQTT publishing automatically** apply on each launch, including login. Both default to off. Save an MQTT connection before enabling automatic publishing. Changing broker accounts disables that option. Enable all three switches for unattended operation after login. With only MQTT enabled, manual refreshes can still publish.

CPU power appears in **CPU activity** when available. It updates with **Temps**, along with the fan speed tile. MQTT still sends these sensors under `smc_data`.

## First reading

1. Quit any earlier native build. Extract the app ZIP and open **Mac Telemetry 0.5.4.app**. The build is ad hoc signed and has not been notarized. If macOS blocks it, [build locally](native/Verification.md).
2. Choose **Settings → General → Choose drives…**, select your volumes and press **⌘R**. Check the readings before enabling MQTT.
3. Pick an interval for each group, then click **Start monitoring**. The waveform icon brings the window back after you close it.
4. For Home Assistant, open **Settings → MQTT connection**, enter the broker details and test the connection. In **Readings**, select what to share. Follow [entity setup](native/HomeAssistant.md) to enable discovery.

| Group | Readings | Default interval |
| --- | --- | --- |
| CPU activity | Usage, active frequency and per-thread averages | 60 seconds |
| Temps | Available temperature, fan and power sensors | 30 seconds |
| Drives | Available GB for each selected local volume | 10 minutes |

Set each group to **Off** or any whole number of seconds from 1 to 600. Measurements are read-only. The app never changes fan speeds or power settings.

## Compatibility

The initial target is 8th-generation Intel Core Macs. A 2018 MacBook Air has been sampled directly. The automated tests simulate 17 CPU profiles. Sensor availability depends on the Mac and macOS version. Apple Silicon is outside the current target.

[App and CLI guide](native/README.md) · [Home Assistant and MQTT topics](native/HomeAssistant.md) · [Hardware matrix](native/Compatibility.md) · [Build and test](native/Verification.md)

## Existing Python installations

Swift is the primary implementation. The [Python v0.2.0 collector](PYTHON.md) remains in maintenance mode for critical fixes and security updates. Its launchd setup, file paths and configuration are unchanged. To evaluate Swift alongside it, use a separate MQTT prefix. No credentials, entities or automations migrate automatically.

[MIT license](LICENSE)
