# Mac Telemetry 0.5.1

Open **Mac Telemetry 0.5.1.app** on the Intel Mac running macOS 14 or newer. This patch shares preferences with 0.5.0. Quit that build before starting this one. It starts with MQTT publishing off. No Python, Intel Power Gadget or administrator privileges are required to run the app.

## Monitor this Mac

1. Open **Choose drives…** and check any combination of mounted local volumes. Each row reports available space in decimal GB. APFS volumes can share free space, so avoid adding the values together. The picker can also show mounted disk images. Network shares are excluded.
2. Click the interval next to CPU activity, Thermals & fan or Drives. Use a preset or enter any whole number from 1 to 600 seconds and click **Apply**. Each group can be turned off independently. All selected drives share the Drives interval. These choices persist between launches.
3. Press **⌘R** for one sample or click **Start monitoring** for automatic updates. A CPU measurement takes about one second, so the fastest interval is approximate. Each group runs independently and skips overlapping work. Frequent updates increase CPU and network use.
4. The CPU name includes the rated speed when available. The live MHz values average active time over a one-second sample. Threads sharing a physical core may be active at different times. A dash means no reading was available. Native counters and SMC sensors depend on the Mac and OS version.

The app matches volumes by UUID when available, falling back to the mount path. A disconnected volume with a known UUID keeps its selection. Reconnect it to resume readings.

## Publish only the readings you want

Open **MQTT → Readings**. Use **None** to start with an empty selection, then check individual values or drives. **All** selects the current list. Save to persist the selection. Local monitoring continues independently. After saving a selection, check new drives here before publishing them.

Open **MQTT → Entity setup** for the in-app walkthrough or follow the [Home Assistant guide](HomeAssistant.md). Publishing is opt-in each session. The standalone command-line sampler keeps its single-drive default and does not read dashboard preferences.

## Build and verification

Run `./build-app.sh` from this folder with the Swift compiler and macOS SDK installed. Run `./test-core.sh`, `./test-menu.sh` and `./test-mqtt.sh` after building. The MQTT integration test uses Python 3 and Mosquitto tools for an isolated broker. See [verification](Verification.md).

## Intel compatibility

See the [hardware matrix and offline testing instructions](Compatibility.md). Refresh once before choosing MQTT sensors to narrow the list to detected SMC readings. The dashboard identifies TPCD and TCSA by their sensor codes because hardware labels can differ. The existing MQTT keys remain unchanged. Review legacy automations using gpu_temp or package_temp before relying on their physical location.
