# Changelog

## v0.5.8 — Live readings in the menu bar

- Click the menu bar icon to check CPU activity, temperature, power, fan speed, battery level, charging target, drive space and MQTT status. The menu uses the dashboard’s existing samples.
- Choose **Refresh Now** to take a sample or **Open Mac Telemetry** to show the main window.
- With the main window active, choose **Mac Telemetry → About Mac Telemetry** to check the version. Close the window with ⌘W to keep monitoring in the menu bar.

## v0.5.7 — Battery level and charging target

- See the internal battery level and the active firmware charging target in **Temps & battery**. Mac Telemetry reads both values without changing how the Mac charges.
- Publish either percentage independently from **Settings → Readings**. If you saved a custom selection, select the new readings to include them.
- MQTT sends `battery_pct` and `charge_target_pct` in the existing `smc_data` JSON. Unsupported readings are omitted. The target requires a readable Intel SMC BCLM register.

## v0.5.6 — CPU, temperature and fan insights

- Compare the lowest and highest active thread averages for the same one-second sample. Each thread excludes time spent idle.
- See active CPU frequency as a percentage of the nominal base frequency. Above 100% means the average exceeded the base clock.
- See the hottest core and the mean of the available core sensors.
- Show each fan’s RPM as a percentage of its hardware maximum when available. Values are capped at 100%.
- Select the new readings individually in Settings → Readings. Existing saved selections remain unchanged.

## v0.5.5 — Live menu bar and recent trends

- Choose CPU usage, CPU temperature, fan speed or CPU power in **Settings → General → Menu bar**. The default stays icon only. Pausing hides the reading.
- Optionally start with the window closed. Click the menu bar icon to open the dashboard.
- Track up to 30 samples in the CPU, temperature and single-fan tiles. Hover over a chart for the range. Dual-fan Macs keep both RPM values.
- Refresh enabled sensors on wake during monitoring. Paused sessions stay paused.
- Flag MQTT errors in the menu bar. Click **Retry now** on the dashboard to retry immediately. Existing launch preferences, MQTT topics and selections carry over.

- Archive the Python v0.2.0 collector and make its workflow manual-only. No routine maintenance or security updates are planned.
- Add a dashboard preview, hardware reports and private security reporting.
- Build the test broker separately for Intel CI and add an optional Developer ID release procedure.

## v0.5.4 — Clearer readings and automatic startup

- Pair CPU frequency and power side by side. Give each temperature its own labeled value.
- Show TPCD as Chipset and TCSA as CPU System Agent. Keep the hardware codes in tooltips and preserve MQTT keys and entity IDs.
- Display read-only intervals on the dashboard. Change intervals and choose drives in Settings → General.
- Add independent options to start monitoring and enable MQTT publishing on launch. Both default to off. Save a broker first. Changing broker accounts disables automatic publishing.

## v0.5.3 — Dashboard and startup settings

- Show CPU power in CPU activity and keep both fan readings in the fan tile. The Temps card shows only temperatures.
- Open Settings from the top-right gear or ⌘, to manage startup, sampling, drives and MQTT.
- Add an optional macOS login item. Opening the app leaves monitoring and publishing off.
- Preserve sampling intervals, MQTT topics and payloads.

## v0.5.2 — Swift builds and release verification

- Swift is the primary implementation. Python v0.2.0 remains available for existing launchd installations in maintenance mode.
- Build the Swift package, Intel menu bar app, sampler and offline reporter in GitHub Actions. Run all four Swift test suites, including MQTT against a temporary broker.
- Validate the Intel architecture, macOS 14 deployment target, bundle version and signatures before packaging the app and command-line tools separately with SHA-256 checksums.
- Make the monitoring test wait for actual samples on busy runners. Keep the one-second polling assertion.
- Warn about topic prefixes that could overlap a Python collector under `macos-telemetry/`.
- Separate installation, Home Assistant, hardware compatibility, build and Python maintenance instructions.

No changes to MQTT payloads, sampling defaults or existing Python installations.

## v0.5.1 — native Swift prerelease

First published Swift build. The Python v0.2.0 service and its configuration remain unchanged.

- Keep valid sensor and logical CPU readings when individual probes fail. Withhold the overall frequency when counters are incomplete.
- Probe up to six temperature channels and two fans. Adapt the sensor list to the readings available on each Mac.
- Add offline tests for 17 Intel CPU profiles, five thread layouts and 34 simulated sensor configurations. Only MacBookAir8,1 has been sampled directly.

### Earlier local milestones included in this release

- **0.5.0** added multi-volume monitoring, 1–600 second intervals, CPU identification, per-reading MQTT selection and Home Assistant setup instructions.
- **0.4.0** replaced Intel Power Gadget in the Swift app with native active-frequency readings.
- **0.3.0** added MQTT settings and optional Home Assistant discovery to the native menu bar app.

## v0.2.0 — prerelease

- Reject malformed SMC strings, wrong units and negative power or fan readings.
- Add a read-only doctor and separate temporary MQTT client identities for checks.
- Add publisher availability with Last Will, per-group health and optional Home Assistant discovery.
- Rotate application logs in the example LaunchAgent.
- Exercise failure recovery with a temporary Mosquitto broker.
- Keep existing measurement topics, JSON keys, polling defaults and manual setup.
