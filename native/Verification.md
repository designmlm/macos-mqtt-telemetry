# Verification · 0.5.1

- Built the x86_64 app and verified its ad hoc signature and weak IOReport linkage.
- Passed 13 core checks, 11 frequency checks and the seven captured SMC fixture readings. Updated the incomplete-pair test to require the surviving thread alone.
- Passed all 17 synthetic CPU profiles across five layouts and 34 simulated sensor configurations.
- On MacBookAir8,1 running macOS 14.8.9 the CLI returned all four logical CPU readings, aggregate frequency, utilization, seven SMC values and available drive space. The offline helper captured three samples. All three replayed through the MQTT encoder.
- Verified one-second monitoring, custom intervals, saved selections and two mounted volumes in an isolated preferences suite.
- A temporary loopback broker rejected invalid credentials and verified filtered publication, 15 retained discovery configurations and four state messages for the full fixture.
- The GUI compiled but was not exercised interactively for this patch. No other physical models or operating systems were tested. Production MQTT and Home Assistant were excluded.
