# Create Home Assistant sensors

**MQTT discovery creates the entities automatically.** No YAML is needed. The Mac and Home Assistant must reach the same MQTT broker.

1. In Home Assistant, go to **Settings → Devices & services**. Open **MQTT**, or add the MQTT integration and configure the broker. Check that discovery is enabled with the default prefix `homeassistant`.
2. In Mac Telemetry, choose the drives and enable the desired sampling groups. Open **MQTT → Connection**. Enter the broker host, port and credentials. Use the broker’s network address when it runs on another machine. Loopback refers to the Mac itself. Use a distinct state prefix for each publisher. **Test connection** checks login without sending telemetry.
3. In **Readings**, click **None** and select a few values, for example CPU usage and free space for each drive. You can copy the state topics shown here.
4. Back in **Connection**, turn on **Home Assistant discovery** and **Publish readings this session**. Click **Save & enable** and press **⌘R** on the dashboard. Start monitoring for continuing updates. Enable publishing again after relaunching the app.
5. In **Settings → Devices & services → MQTT**, open the device list and find **Mac Telemetry (Swift)**. Open its sensors to see their assigned entity IDs. To display them, edit a dashboard, add an Entities card and select the sensors.

## If readings are missing

- Only selected readings with valid samples are advertised. Check the local dashboard, selected drives and collection intervals. Wait for another sample if the first state was sent before Home Assistant subscribed.
- The broker must allow the Mac to publish both state topics and `homeassistant/sensor/+/+/config` and allow Home Assistant to read them. In Home Assistant’s MQTT configuration, listen to `mac/monitor/swift/#` if using the default state prefix. CPU usage appears as `cpu_util` in the JSON at `mac/monitor/swift/powerlog`. Thermal and fan readings use `smc_data`. Each drive sends a number in GB to its own topic shown in Readings.
- Discovery messages are retained. Live states are not retained. Unchecking a value stops future publication without deleting old discovery records. Existing entities may remain listed or become unavailable. Disable unwanted entities in Home Assistant. The sensor expiry is three sampling intervals with a 15-second minimum.

See [Home Assistant’s MQTT discovery documentation](https://www.home-assistant.io/integrations/mqtt/#mqtt-discovery).
