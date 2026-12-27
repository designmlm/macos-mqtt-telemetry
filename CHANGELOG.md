# Changelog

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
