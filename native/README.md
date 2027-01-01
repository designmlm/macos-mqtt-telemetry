# Mac Telemetry 0.5.8

Open **Mac Telemetry 0.5.8.app** on the Intel Mac running macOS 14 or newer. This patch shares preferences with earlier 0.5 builds. Quit that build before starting this one. MQTT publishing defaults to off. No Python, Intel Power Gadget or administrator privileges are required to run the app.

[Download the prerelease](https://github.com/designmlm/macos-mqtt-telemetry/releases/tag/v0.5.8) · [Build and test](Verification.md) · [Home Assistant](HomeAssistant.md) · [Intel models](Compatibility.md)

## Settings

In **Settings → General → Menu bar**, choose a live CPU, temperature, fan or power reading. It uses the existing refresh interval and disappears when paused or unavailable. Select **Start in the menu bar with the window closed** for quiet launches. Click the icon to see readings and MQTT status, refresh now or choose **Open Mac Telemetry**. With the window active, choose **Mac Telemetry → About Mac Telemetry** to check the version.

Hover over a dashboard chart for the low and high of up to 30 recent readings. CPU usage uses a 0–100% scale. Temperature and fan charts adapt to the sampled range. Dual-fan Macs show both speeds instead. Starting monitoring or waking during monitoring starts a fresh series.

Click the top-right gear or press **⌘,**. In **General**, set refresh intervals, select drives or enable **Open on startup** to launch the app at login. General changes apply immediately. If macOS requests approval, follow the link to Login Items.

**Start monitoring automatically** and **Enable MQTT publishing automatically** apply on each launch, including login. Both default to off. Save an MQTT connection before enabling automatic publishing. Changing broker accounts disables that option. For unattended publishing, enable Open on startup, automatic monitoring and automatic MQTT publishing. With only MQTT enabled, manual refreshes can still publish.

The battery level comes from macOS. The charging target shows the active Intel SMC limit (BCLM) when available. Both are read-only. For a saved custom MQTT selection, enable each in **Settings → Readings**.

CPU power appears in **CPU activity** when available. It updates with **Temps & battery**, along with the fan speed tile. MQTT still sends these sensors under `smc_data`.

## Monitor this Mac

1. Open **Settings → General → Choose drives…** and check any combination of mounted local volumes. Each row reports available space in decimal GB. APFS volumes can share free space, so avoid adding the values together. The picker can also show mounted disk images. Network shares are excluded.
2. In General, click the interval next to CPU activity, Temps & battery or Drives. Use a preset or enter any whole number from 1 to 600 seconds and click **Apply**. Each group can be turned off independently. All selected drives share the Drives interval. These choices persist between launches.
3. Press **⌘R** for one sample or click **Start monitoring** for automatic updates. A CPU measurement takes about one second, so the fastest interval is approximate. Each group runs independently and skips overlapping work. Frequent updates increase CPU and network use.
4. The CPU name includes the rated speed when available. The live MHz values average active time over a one-second sample. Threads sharing a physical core may be active at different times. A dash means no reading was available. Native counters and SMC sensors depend on the Mac and OS version.

The app matches volumes by UUID when available, falling back to the mount path. A disconnected volume with a known UUID keeps its selection. Reconnect it to resume readings.

## Publish only the readings you want

Open **Settings → Readings**. Use **None** to start with an empty selection, then check individual values or drives. **All** selects the current list. Save to persist the selection. Local monitoring continues independently. After saving a selection, check new drives here before publishing them.

Open **Settings → Entity setup** for the in-app walkthrough or follow the [Home Assistant guide](HomeAssistant.md). Publishing is optional. The standalone command-line sampler keeps its single-drive default and does not read dashboard preferences.

## What persists

Drive selections, intervals, broker settings and the saved list of published readings persist locally. The MQTT password is stored in macOS Keychain. Closing the window keeps the app in the menu bar. Choose **Open Mac Telemetry** from the waveform menu to reopen it. Quit ends the process. The app installs no background service.

## Command-line tools

The optional tools archive contains two standalone Intel executables. Run them from the extracted directory.

```sh
./MacTelemetry --once
./MacTelemetry --seconds 60
./CompatibilityReport > report.json
```

The sampler writes JSON records for CPU activity, SMC readings and a single default drive. It prefers a volume mounted at `/Volumes/External SSD` and otherwise uses the startup volume. A partial sample can return a nonzero exit status. The reporter records three CPU and SMC samples for [offline compatibility checks](Compatibility.md). Neither tool publishes to MQTT.

## Interpreting sensors

Refresh once before choosing MQTT sensors to narrow the list to detected SMC readings. The [Intel Mac sensor catalog](https://github.com/acidanthera/VirtualSMC/blob/master/Docs/iStat.txt) identifies TPCD as the chipset (Platform Controller Hub) and TCSA as the CPU System Agent. Hover over the readings for the hardware codes. Existing MQTT keys `gpu_temp` and `package_temp` are preserved for compatibility. Confirm the sensor location on your model before relying on these in automations.

## Derived readings

The CPU sample includes `thread_low_mhz` and `thread_high_mhz` for the range across active logical CPU averages during one second. Idle threads are excluded. Incomplete counter sets suppress the range. `cpu_base_pct` is the weighted active frequency divided by the nominal clock from `hw.cpufrequency`, multiplied by 100. It can exceed 100% and does not indicate a requested clock or diagnose throttling.

The SMC sample includes `core_peak_c` and `core_mean_c` for the hottest and mean of the available core readings. `fan_pct` and `fan2_pct` use the corresponding F0Mx and F1Mx limits and cap the result at 100%. Missing or invalid inputs suppress the corresponding reading. The app does not change any hardware settings.
