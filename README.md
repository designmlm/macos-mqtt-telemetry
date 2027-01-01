# Mac Telemetry for Intel Macs

Monitor CPU activity, temperatures, fan speed and drive space from your Mac’s menu bar. Use it locally or send selected readings to Home Assistant over MQTT. MQTT publishing is off by default.

**Intel preview · macOS 14 or later.** Designed for 8th-generation Intel Core Macs. Sampled on a 2018 MacBook Air. Check the [model list](native/Compatibility.md) before downloading. Apple silicon is outside the current target.

[Download v0.5.8 for Intel](https://github.com/designmlm/macos-mqtt-telemetry/releases/download/v0.5.8/Mac-Telemetry-v0.5.8-Intel.zip) · [Checksums](https://github.com/designmlm/macos-mqtt-telemetry/releases/tag/v0.5.8) · [Build from source](native/Verification.md)

This preview is ad hoc signed and has not been notarized. macOS may block it.

<img src="docs/dashboard.png" width="556" alt="Mac Telemetry dashboard showing CPU activity, temperatures, fan speed and drive space">

The CPU panel shows active thread averages, their range and the CPU frequency relative to its base clock. Temps & battery shows the current hottest core and core average. Fan percentages use the hardware maximum when available.

## Get your first reading

1. Quit older versions, unzip and move Mac Telemetry to Applications. Open the app.
2. Press **⌘R**. Allow about a second for CPU readings. A dash means a reading was unavailable.
3. Choose volumes in **Settings → General** if you want drive space. Click **Start monitoring** for automatic updates.
4. Optionally [connect Home Assistant](native/HomeAssistant.md). Choose TLS before entering credentials and select only the readings you want to share.

| Group | Readings | Default interval |
| --- | --- | --- |
| CPU activity | Usage, active frequency and per-thread averages | 60 seconds |
| Temps & battery | Temperature, fan, power and battery readings | 30 seconds |
| Drives | Available GB for each selected local volume | 10 minutes |

Set each group to **Off** or any whole number of seconds from 1 to 600. Measurements are read-only. The app never changes fan speeds or power settings.

Close the window to keep monitoring in the menu bar. Choose **Open Mac Telemetry** from the waveform menu to reopen it.

## Settings

In **Settings → General → Menu bar**, choose a live CPU, temperature, fan or power reading. It uses the existing refresh interval and disappears when paused or unavailable. Select **Start in the menu bar with the window closed** for quiet launches. Click the icon to see readings and MQTT status, refresh now or choose **Open Mac Telemetry**. With the window active, choose **Mac Telemetry → About Mac Telemetry** to check the version.

Hover over a dashboard chart for the low and high of up to 30 recent readings. CPU usage uses a 0–100% scale. Temperature and fan charts adapt to the sampled range. Dual-fan Macs show both speeds instead. Starting monitoring or waking during monitoring starts a fresh series.

Click the top-right gear or press **⌘,**. In **General**, set refresh intervals, select drives or enable **Open on startup** to launch the app at login. General changes apply immediately. If macOS requests approval, follow the link to Login Items.

**Start monitoring automatically** and **Enable MQTT publishing automatically** apply on each launch, including login. Both default to off. Save an MQTT connection before enabling automatic publishing. Changing broker accounts disables that option. For unattended publishing, enable Open on startup, automatic monitoring and automatic MQTT publishing. With only MQTT enabled, manual refreshes can still publish.

The battery level comes from macOS. The charging target shows the active Intel SMC limit (BCLM) when available. Both are read-only. For a saved custom MQTT selection, enable each in **Settings → Readings**.

CPU power appears in **CPU activity** when available. It updates with **Temps & battery**, along with the fan speed tile. MQTT still sends these sensors under `smc_data`.

## Compatibility

The automated tests simulate 17 CPU profiles. Available sensors depend on your Mac and macOS version. [Report results from your Mac](https://github.com/designmlm/macos-mqtt-telemetry/issues/new?template=hardware-report.md) to help expand physical coverage.

[App and CLI guide](native/README.md) · [Home Assistant and MQTT topics](native/HomeAssistant.md) · [Hardware matrix](native/Compatibility.md) · [Build and test](native/Verification.md)

[![Swift build and tests](https://github.com/designmlm/macos-mqtt-telemetry/actions/workflows/swift.yml/badge.svg?branch=main)](https://github.com/designmlm/macos-mqtt-telemetry/actions/workflows/swift.yml)

## Existing Python installations

**[Archived Python collector (v0.2.0)](PYTHON.md)** — The code and setup guide remain available for existing installations. No routine maintenance or security updates are planned. Specific requests may be considered through GitHub Issues. Use Swift for new installations. When running both, choose separate MQTT prefixes. Settings and entity IDs do not migrate automatically.

[Contribute](CONTRIBUTING.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md) · [MIT license](LICENSE)
