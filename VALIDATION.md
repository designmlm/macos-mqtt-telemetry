# Release candidate validation

## Audit and release changes

The source reviewed was a saved production-era collector and its companion migration script. The running Mac's actual filesystem and launchd state were not accessible during this preparation; exact live-version equivalence is unverified. The production scripts and service configuration have not been changed.

- Removed the dependency on a home-directory shell file containing MQTT settings.
- Removed installation-specific identities, paths, discovery IDs and migration labels.
- Replaced per-publication CLI processes (including credentials in process arguments) with a single persistent MQTT connection. Local dependencies are not vendored.
- Retained separate 30/60/600-second polling defaults and bulk SMC reads. Hardware paths and enabled collectors are configurable.
- Introduced a separate topic namespace, example manual Home Assistant sensors, and a separate optional launchd agent.
- Preserved read-only local preview and added timeouts, missing-mount checking, partial readings and isolated error handling.
- Examples and tests contain synthetic values, not real telemetry or credentials.

## Tests

18 automated tests passed on Python 3.12.16 on Linux. They cover SMC and PowerLog parsing, mount safety, configuration validation, secret-file permissions, MQTT TLS/publish calls using a mock client, launchd plist syntax, one-shot scheduling and failure isolation. Python compilation also checked.

## Before the first public release

- Compare saved source with the live Intel Mac collector (read only).
- Run a one-shot local preview on the physical Mac; verify all readings and actual SMC/PowerLog units.
- Start a test-only node with the real MQTT client dependency installed; verify authentication, reconnects and broker messages without touching the production topic.
- Validate the example configuration in Home Assistant and inspect the resulting entities.
- Confirm license/copyright attribution, third-party prerequisites, and public visibility with the owner.

This release candidate does not claim measured resource usage, Apple Silicon compatibility or validated on-device installation.
