# macOS MQTT Telemetry

A small, read-only telemetry collector for repurposed Intel Macs running as home servers. Send hardware metrics to an MQTT broker and display them in Home Assistant, without running a full monitoring stack.

## Choose an edition

| Edition | Best for | Getting started |
| --- | --- | --- |
| **Swift 0.5.1 prerelease** | Interactive monitoring on Intel Macs with macOS 14 or newer | [Native app](native/README.md) · [Home Assistant](native/HomeAssistant.md) · [Compatibility](native/Compatibility.md) |
| **Python 0.2.0 prerelease** | An unattended service managed by launchd | [Python setup](#python-collector) · [Validation](VALIDATION.md) |

The native app reads CPU activity, available SMC sensors and free space on selected drives. It starts with publishing off. No Intel Power Gadget or Python runtime is required. Only the MacBookAir8,1 has been checked on physical hardware. The other targeted CPU models have simulated coverage.

### Try the native app

Download the app archive from the [v0.5.1 prerelease](https://github.com/designmlm/macos-mqtt-telemetry/releases/tag/v0.5.1) or build it locally with the Swift compiler and macOS SDK.

```sh
cd native
./build-app.sh
open "Mac Telemetry 0.5.1.app"
```

Press **⌘R** to check local readings. Choose your volumes before configuring **MQTT → Readings**. Keep the Swift state prefix separate from any running Python collector. The native app does not import Python settings, install a service or replace the existing collector. The bundled app is ad hoc signed for testing and has not been notarized. macOS may block downloaded builds.

## Python collector

The following instructions apply to the Python edition only.

Originally developed to consolidate separate temperature, CPU and external-storage monitoring scripts on an older MacBook Air. This standalone edition uses a single Python process, a reusable MQTT connection and independent polling intervals.

> **Compatibility:** v0.2.0 prerelease for Intel Macs. SMC keys and their interpretation vary by model; Intel Power Gadget (PowerLog) is a legacy dependency and may not be available or work on newer macOS releases. Apple Silicon is not validated. Disable unavailable collectors. Loopback Mosquitto tests pass. Physical Mac and live Home Assistant validation remain pending.

## Upgrading to v0.2.0

Keep your existing JSON and manual sensors. The three state topics, payloads and 30/60/600-second defaults are unchanged. Continuous mode adds availability and health under your node. Check broker permissions before upgrading. Discovery is optional and disabled by default. For a side-by-side trial use a fresh node ID, folder and launchd label. Do not start a second daemon with the production node ID.

## How it works

```mermaid
flowchart LR
  S[SMC: 30 s] --> C[Python collector]
  P[PowerLog: 60 s] --> C
  D[Mounted SSD: 600 s] --> C
  C -->|JSON over MQTT| B[MQTT broker]
  B --> H[Home Assistant]
```

| Group | Default interval | Metrics |
| --- | ---: | --- |
| SMC | 30 s | CPU package, two CPU cores, SMC package and GPU temperatures; fan RPM; processor power |
| PowerLog | 60 s | CPU utilisation; current, minimum, maximum and requested frequency |
| External SSD (optional) | 600 s | Available space in decimal GB |

SMC and PowerLog publish just the supported, finite readings they can parse. A missing volume does not accidentally report the system drive's free space. A failed collector does not prevent other collectors from running. The daemon retries at the next scheduled interval.

## Requirements

- macOS on Intel hardware; Python 3.10 or later.
- An independently installed SMC command-line utility compatible with `smc -l` and, optionally, `smc -k KEY -r`. Verify its provenance, availability, output format and permission requirements first. This repository does not distribute an SMC binary.
- Intel Power Gadget with the `PowerLog` CLI, if CPU utilisation/frequency is desired. Use an existing trusted installation; no third-party binaries are bundled. Disable this collector if PowerLog is unavailable.
- An MQTT broker and an account permitted to publish to the selected node's topics, for example Home Assistant with a separate MQTT broker. A local preview does not require MQTT credentials or the Paho package.

## Installation

Download or clone this repository into a folder dedicated to telemetry. Do not copy it over an existing production publisher.

```sh
cd macos-mqtt-telemetry
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
cp examples/config.example.json config.json
chmod 600 config.json
```

Edit `config.json`: choose a unique `node_id`, set the actual executable paths, disable unavailable collectors and set `ssd_mount` to an absolute mounted-volume path (or leave it null).

For MQTT, edit the host, port and username. The example uses TLS on port 8883; use the broker's actual TLS endpoint and a CA file if it uses a private CA. The default TLS setup verifies certificates and hostnames. For a trusted, isolated network where TLS is unavailable, you may explicitly set `tls: false` and port 1883; MQTT credentials and data then travel unencrypted. Do not expose that endpoint publicly.

Create the password file without putting the secret in shell history or process arguments:

```sh
umask 077
cat > mqtt.secret
# Type the MQTT password, then press Return and Ctrl-D.
chmod 600 mqtt.secret
```

Never commit the password file, live configuration, logs or private CA material. Password and CA paths may be relative to the configuration file. Username and password file can both be null for an intentionally unauthenticated broker.

### Diagnostics

Run `.venv/bin/python telemetry.py --config config.json --doctor` first. It checks enabled collectors and lists missing fields. A partial set may be normal on another Mac model. Missing collectors, broker failures and unsupported hosts return 1. Invalid configuration returns 2. A configured broker is contacted with a temporary identity, without publishing or setting a Last Will. It checks connectivity and authentication only. Set `mqtt` to null to stay entirely local. The doctor cannot verify publish permissions or physical sensor identity.

### Check the Mac before publishing

```sh
.venv/bin/python telemetry.py --config config.json --once
```

This performs one read-only sampling pass, prints JSON locally, and never opens an MQTT connection. Check the sensor values against trusted hardware tools; unsupported readings are omitted. SMC key names alone do not guarantee that a given sensor represents the same physical component on every Mac.

To test a separate MQTT namespace, use a unique test node ID in the config, then run:

```sh
.venv/bin/python telemetry.py --config config.json --once --publish
```

Verify the messages at the broker before enabling continuous publishing:

```sh
.venv/bin/python telemetry.py --config config.json --publish
```

Press Ctrl-C to stop. If the broker is disconnected, the daemon keeps collecting and retries publication at the next scheduled interval. A one-shot run exits nonzero if any enabled collector or publication fails.

## MQTT topics

For example, with `node_id: "mac-server"`:

| Topic | Example JSON payload |
| --- | --- |
| `macos-telemetry/mac-server/smc` | `{"cpu_package_temp": 62.5, "fan_speed": 2700}` |
| `macos-telemetry/mac-server/powerlog` | `{"cpu_util": 15, "cpu_freq": 1700}` |
| `macos-telemetry/mac-server/ssd` | `{"free_gb": 124.5}` |

Examples are synthetic. Publish uses QoS 1, non-retained state, and a single connection. Multiple installations must use different node IDs (which also form part of the MQTT client ID). Restrict broker write permissions to `macos-telemetry/<node_id>/#`.

## Availability and health

The continuous publisher announces retained `online` on `macos-telemetry/<node_id>/availability` after connecting. Clean shutdown publishes retained `offline`. The broker also publishes that value via Last Will when it detects an unexpected disconnect. This describes the publisher connection. Individual sensors still need expiry, especially after broker restarts.

Each scheduled attempt sends non-retained JSON to `macos-telemetry/<node_id>/health/<group>` with `status` (ok, partial or error), `missing` (absent metric keys) and `sampled_at` (Unix seconds). This reports sampling, not delivery. Unsupported fields count as missing. One-shot publishing uses a separate temporary identity and sends measurements only. Both temporary modes require a broker policy that allows temporary client IDs.

## Home Assistant

### Optional automatic discovery

Set `"discovery": true` at the top level and run continuous publishing. Enable MQTT discovery in Home Assistant with the default prefix. Grant the publisher additional write permission only for `homeassistant/sensor/macos_telemetry_<node_id>/+/config`. Only observed metrics are announced, as up to 13 sensors grouped under a single device. Each configuration is retained, with a stable unique ID, availability topic and expiry of three polling intervals. Configurations are sent again as each group samples after reconnect. Measurements remain non-retained, so new entities may wait one interval for values.

Choose one setup per node to avoid duplicate entities. Existing manual IDs are distinct from discovery IDs. Test discovery on a separate node before changing dashboards. To remove retained discovery entries, stop that publisher and publish an empty retained payload to each exact configuration topic it created. For example, the fan key ends in `/fan_speed/config`. Disabling discovery does not erase existing broker records. Never clear another node's records.

### Manual configuration

[examples/home-assistant.yaml](examples/home-assistant.yaml) defines all 13 example MQTT sensors with appropriate units and expiry, using the grouped topics above. The manual configuration works without discovery. Add `availability_topic: "macos-telemetry/mac-server/availability"` to each sensor if you want connection status as well as expiry.

1. Configure Home Assistant's MQTT integration with the same broker.
2. Merge the example sensors into the existing `mqtt:` configuration; do not duplicate that top-level key. Remove unneeded/unsupported sensors.
3. Replace the example node ID, display names and unique IDs for each Mac. If you change intervals, adjust `expire_after` (the examples use three times the respective defaults).
4. Validate the Home Assistant configuration and reload MQTT entities or restart Home Assistant as appropriate.
5. Verify the readings before using them in automation. A missing field is rendered as unavailable/unknown rather than a fabricated zero; failed whole-group publications expire.

## Run automatically with launchd (optional)

After manual testing on a separate node ID, copy the example plist to the user's LaunchAgents folder and edit every `REPLACE_PROJECT_PATH` to the absolute project directory. Make sure that directory is private and writable. Use the actual installed virtual environment path; launchd does not expand shell variables or tildes.

```sh
mkdir -p ~/Library/LaunchAgents
cp examples/io.github.macos-mqtt-telemetry.plist ~/Library/LaunchAgents/
# Edit all REPLACE_PROJECT_PATH placeholders in the copied file first.
plutil -lint ~/Library/LaunchAgents/io.github.macos-mqtt-telemetry.plist
launchctl bootstrap "gui/$(id -u)" ~/Library/LaunchAgents/io.github.macos-mqtt-telemetry.plist
launchctl print "gui/$(id -u)/io.github.macos-mqtt-telemetry"
```

This is a user LaunchAgent, not a root daemon: it starts in a logged-in GUI session. It does not configure login or wake behaviour. Avoid running two publishers using the same node ID. The updated plist uses `--log-file` for rotating application logs (1 MiB per file plus three backups). Run manually first because the plist discards standard error. Older plists must be updated to enable rotation. No normal publishing successes are logged.

To stop/uninstall this agent only:

```sh
launchctl bootout "gui/$(id -u)/io.github.macos-mqtt-telemetry"
rm ~/Library/LaunchAgents/io.github.macos-mqtt-telemetry.plist
```

## Configuration reference

| Key | Default | Description |
| --- | --- | --- |
| `node_id` | `mac-server` | Unique lowercase ID, 1–63 characters; letters, digits, hyphens and underscores |
| `smc_path` | `/usr/local/bin/smc` | Absolute SMC CLI path |
| `powerlog_path` | `/Applications/Intel_Power_Gadget/PowerLog` | Absolute PowerLog CLI path |
| `ssd_mount` | null | Absolute external volume mount, null disables SSD |
| `smc_enabled`, `powerlog_enabled` | true | Enable available collectors |
| `smc_bulk` | true | Single bulk SMC read; false reads known keys individually |
| `smc_interval`, `powerlog_interval`, `ssd_interval` | 30, 60, 600 | Integer seconds, minimum 5 |
| `discovery` | false | Enable retained Home Assistant discovery for observed metrics in daemon mode |
| `mqtt` | null | Broker settings; required for publishing |
| `mqtt.host`, `mqtt.port` | required, 8883 | Broker endpoint |
| `mqtt.username`, `mqtt.password_file` | null | Both null or both specified; private password file |
| `mqtt.tls`, `mqtt.ca_file` | true, null | TLS verification and optional CA file |

## Development and validation

```sh
python3 -m unittest discover -s tests -v
```

Default tests use synthetic fixtures and mocks. To include real local MQTT tests, install Mosquitto 2.x and Paho, then run `RUN_MQTT_TESTS=1 python3 -m unittest discover -s tests -v`. The suite starts a temporary loopback broker on a dynamic port. GitHub Actions provides a proposed Linux/macOS test matrix. A macOS runner does not substitute for validation on supported physical Intel hardware.

This standalone edition is deliberately **not a drop-in migration** for a legacy publisher: it uses a new MQTT namespace and Home Assistant IDs, independent credentials and a separate launchd label. Existing dashboards and automations are not modified.

See [VALIDATION.md](VALIDATION.md) for release validation details.

## Licence

MIT. External command-line utilities and Python dependencies remain subject to their own licences.
