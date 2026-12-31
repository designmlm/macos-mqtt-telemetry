# Create Home Assistant sensors

**MQTT discovery creates the entities automatically.** No YAML is needed. The Mac and Home Assistant must reach the same MQTT broker.

1. In Home Assistant, go to **Settings → Devices & services**. Open **MQTT**, or add the MQTT integration and configure the broker. Check that discovery is enabled with the default prefix `homeassistant`.
2. In Mac Telemetry, choose the drives and enable the desired sampling groups. Open **Settings → MQTT connection**. Enter the broker host and port, then choose TLS before entering credentials. Changing the host, port, transport or username clears the password field and turns off publishing in the settings form. Use the broker’s network address when it runs on another machine. Loopback refers to the Mac itself. Use a distinct state prefix for each publisher. **Test connection** checks login without sending telemetry.
3. In **Readings**, click **None** and select a few values, for example CPU usage and free space for each drive. You can copy the state topics shown here.
4. Back in **MQTT connection**, turn on **Home Assistant discovery** and **Publish readings this session**. Click **Save & enable** and press **⌘R** on the dashboard. Start monitoring for continuing updates. For automatic publishing on future launches, enable it in **Settings → General**.
5. In **Settings → Devices & services → MQTT**, open the device list and find **Mac Telemetry (Swift)**. Open its sensors to see their assigned entity IDs. To display them, edit a dashboard, add an Entities card and select the sensors.

## If readings are missing

- Only selected readings with valid samples are advertised. Check the local dashboard, selected drives and collection intervals. Wait for another sample if the first state was sent before Home Assistant subscribed.
- The broker must allow the Mac to publish its state topics and discovery records under `homeassistant/sensor/<device>/+/config` and allow Home Assistant to read them. In Home Assistant’s MQTT configuration, listen to `mac/monitor/swift/#` if using the default state prefix. CPU usage appears as `cpu_util` in the JSON at `mac/monitor/swift/powerlog`. Thermal, fan and battery readings use `smc_data`. Each drive sends a number in GB to its own topic shown in Readings.
- Discovery messages are retained. Live states are not retained. Unchecking a value stops future publication without deleting old discovery records. Existing entities may remain listed or become unavailable. Disable unwanted entities in Home Assistant. The sensor expiry is three sampling intervals with a 15-second minimum.

See [Home Assistant’s MQTT discovery documentation](https://www.home-assistant.io/integrations/mqtt/#mqtt-discovery).

## Connection status

A warning triangle replaces the waveform when MQTT reports an error. Open the dashboard for the message. **Retry now** retries a failed startup or sends pending updates without waiting for the automatic retry. Hover over the dashboard MQTT status for the last acknowledgement when available.

## Pause or stop publishing

**Pause** stops scheduled sampling. Manual refreshes, drive selection changes, work in progress and queued retries can still send readings. To prevent publishing on future launches, disable automatic MQTT publishing in General. To disconnect now, turn off **Publish readings this session** and save. Discovery records already on the broker remain in place.

## Topic reference

The default state prefix is `mac/monitor/swift`. Set a unique prefix on each Mac. Prefer TLS with a trusted broker certificate. Without TLS, credentials and readings travel unencrypted. The app stores the password in Keychain.

| Suffix under the state prefix | Payload |
| --- | --- |
| `powerlog` | JSON with selected `cpu_util` (%), `cpu_freq` (MHz) and `logical_N_mhz` values. The topic retains its historical name. |
| `smc_data` | JSON with available temperatures (°C), fan speeds (RPM), processor power (W), battery level (`battery_pct`) and charging target (`charge_target_pct`), both in percent |
| `external_ssd_free_gb` | Numeric GB for the legacy mount path `/Volumes/External SSD` |
| `drives/disk_<id>/free_gb` | Numeric GB for each other selected volume |

Copy exact topics from **Settings → Readings**. Discovery uses retained configurations at `homeassistant/sensor/<device>/<key>/config`. Configuration names for storage include the volume name. Disable discovery if those names should stay local. The Python YAML example uses different topics and IDs.
