# macOS MQTT Telemetry

A small, read-only telemetry collector for repurposed Intel Macs running as home servers. Send hardware metrics to an MQTT broker and display them in Home Assistant, without running a full monitoring stack.

Originally developed to consolidate separate temperature, CPU and external-storage monitoring scripts on an older MacBook Air. This standalone edition uses a single Python process, a reusable MQTT connection and independent polling intervals.

> **Compatibility:** Initial release candidate for Intel Macs. SMC keys and their interpretation vary by model; Intel Power Gadget (PowerLog) is a legacy dependency and may not be available or work on newer macOS releases. Apple Silicon is not validated. Disable unavailable collectors. Hardware and real-broker validation of this standalone edition are pending.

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

## Home Assistant

[examples/home-assistant.yaml](examples/home-assistant.yaml) defines all 13 example MQTT sensors with appropriate units and expiry, using the grouped topics above. This release intentionally uses explicit YAML rather than automatic discovery, so entity names and configuration remain under the user's control.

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

This is a user LaunchAgent, not a root daemon: it starts in a logged-in GUI session. It does not configure login or wake behaviour. Avoid running two publishers using the same node ID. Errors go to `telemetry.log`; monitor/rotate this file if using long-running unattended service. No normal publishing successes are logged.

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
| `mqtt` | null | Broker settings; required for publishing |
| `mqtt.host`, `mqtt.port` | required, 8883 | Broker endpoint |
| `mqtt.username`, `mqtt.password_file` | null | Both null or both specified; private password file |
| `mqtt.tls`, `mqtt.ca_file` | true, null | TLS verification and optional CA file |

## Development and validation

```sh
python3 -m unittest discover -s tests -v
```

The tests use synthetic fixtures and mocked hardware/MQTT calls; no broker or real Mac is required. GitHub Actions provides a proposed Linux/macOS test matrix. A macOS runner does not substitute for validation on supported physical Intel hardware.

This standalone edition is deliberately **not a drop-in migration** for a legacy publisher: it uses a new MQTT namespace and Home Assistant IDs, independent credentials and a separate launchd label. Existing dashboards and automations are not modified.

See [VALIDATION.md](VALIDATION.md) for release validation details.

## Licence

MIT. External command-line utilities and Python dependencies remain subject to their own licences.
