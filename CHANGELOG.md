# v0.2.0 — prerelease

- Reject malformed SMC strings, wrong units and negative power or fan readings.
- Add a read-only doctor and separate temporary MQTT client identities for checks.
- Add publisher availability with Last Will, per-group health and optional Home Assistant discovery.
- Rotate application logs in the example LaunchAgent.
- Exercise failure recovery with a temporary Mosquitto broker.
- Keep existing measurement topics, JSON keys, polling defaults and manual setup.
