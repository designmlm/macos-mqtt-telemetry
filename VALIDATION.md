# Archived Python validation · v0.2.0

[Archived Python guide](PYTHON.md) · [Swift builds and tests](native/Verification.md)

The Linux test run used Python 3.12, Paho MQTT 2.1.0 and Mosquitto 2.0.21. Run the full suite with Mosquitto 2.x on PATH and the Python requirements installed.

```sh
RUN_MQTT_TESTS=1 python3 -m unittest discover -s tests -v
```

The 29 offline tests cover synthetic sensor parsing, configuration, isolated failures, discovery metadata, log-safe diagnostics, health and MQTT lifecycle. Two local broker tests cover publication, probe coexistence, recovery after broker restart, discovery, clean disconnect and abrupt client termination. They use anonymous loopback transport. A separate loopback test with a temporary certificate and password verified authenticated TLS, all 13 discovery messages, three measurement groups, three health topics, online and offline announcements, and rejection of an invalid password. No production credentials were used.

## Physical validation still needed

1. Use a separate directory and test node ID on an Intel Mac. Run the doctor and a local one-shot preview. Check all seven SMC mappings against trusted tools and confirm PowerLog fields and SSD mount identity. Unknown CLI output may be omitted by the stricter parser.
2. Use test-only MQTT permissions. Check actual authentication, TLS and ACLs. Run the daemon with discovery enabled and compare Home Assistant units, sensor counts, expiry and availability with the example. Test normal stop, sleep/wake and a broker restart in isolation.
3. Confirm log rotation and launchd behavior on the Mac. Measure CPU and memory overhead before any production change. Apple Silicon support is unverified.
