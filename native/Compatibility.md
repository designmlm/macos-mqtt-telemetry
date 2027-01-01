# Intel compatibility · 0.5.8

This release targets Macs with 8th-generation Intel Core processors running macOS 14 or newer. The test baseline is macOS 14.8.9 on MacBookAir8,1. The target excludes other processor generations sold in the same year, including Xeon models. No model whitelist restricts the app.

## Target matrix

The [17 test profiles](Tests/Compatibility/profiles.csv) use the following CPU options. Only the 2018 Air has a live sample. All other entries are software tests.

| Mac | CPU options | Physical cores / logical CPUs |
|---|---|---|
| Air 2018 and 2019 | i5-8210Y | 2 / 4 |
| 13-inch Pro 2018 | i5-8259U, i7-8559U | 4 / 8 |
| 13-inch Pro 2019, four ports | i5-8279U, i7-8569U | 4 / 8 |
| 13-inch Pro 2019 and 2020, two ports | i5-8257U, i7-8557U | 4 / 8 |
| 15-inch Pro 2018 | i7-8750H, i7-8850H, i9-8950HK | 6 / 12 |
| mini 2018 | i3-8100B, i5-8500B, i7-8700B | 4 / 4, 6 / 6, 6 / 12 |
| 21.5-inch 4K iMac 2019 | i3-8100, i5-8500, i7-8700 | 4 / 4, 6 / 6, 6 / 12 |
| 27-inch 5K iMac 2019, 8th-gen options | i5-8500, i5-8600 | 6 / 6 |

For Apple’s configurations, see the [2018 Air](https://support.apple.com/en-us/111933), [MacBook Pro model guide](https://support.apple.com/en-us/108052), [2018 mini](https://support.apple.com/en-us/111912), [21.5-inch iMac](https://support.apple.com/en-us/111963) and [27-inch iMac](https://support.apple.com/en-us/111998). The table shows only the 8th-generation configurations represented in the test data. Apple’s [platform list](https://www.niap-ccevs.org/MMO/Product/st_vid11347-agd.pdf#page=8) includes processor identifiers for several models.

## What the tests establish

Run `./build-app.sh` then `./test-compatibility.sh` on a development Mac. Each profile supplies an artificial reference rate and thread count. The tests exercise counter arithmetic, incomplete pairs, selected sensor decoding paths and MQTT payload generation. One and two fan fixtures are exercised for each CPU. These are deliberately synthetic, including the sensor keys. Actual measurements use the host reference clock. The nominal speed from the CSV is never substituted for a live reading.

SMC probes are independent. The app attempts TC0P, TC1C through TC6C, TCSA, TPCD, PCPT, F0Ac and F1Ac, plus F0Mx and F1Mx for detected fans. A missing or invalid sensor cannot suppress valid peers. A dash indicates missing data. SMC codes can represent different physical locations across models. The original Core 1 and Core 2 labels correspond to TC1C and TC2C. The dashboard uses the [Intel SMC sensor catalog](https://github.com/acidanthera/VirtualSMC/blob/master/Docs/iStat.txt) labels for TPCD (chipset) and TCSA (CPU System Agent). These are conventional identifications, not independently calibrated sensor locations. Fan speed is F0Ac. This list is deliberately limited and may miss other keys.

IOReport is a private macOS interface. Missing counter pairs suppress the aggregate frequency while valid threads and independent CPU usage can still be displayed. An idle thread is omitted. Software tests cannot establish the reference clock accuracy, actual counter availability, sensor meaning or OS compatibility on a different Mac.

## Collect evidence without shipping a Mac

On an Intel Mac, extract the tools ZIP and run this command from the extracted folder with a normal user account.

```sh
./CompatibilityReport > report.json
```

The optional helper takes three samples, then exits. It records model identifier, OS version, CPU model, topology, reference frequency and detected CPU and SMC readings. It omits serial numbers, hostnames, volume names and credentials. It never connects to MQTT or uploads anything. Inspect the JSON before sharing. The local executables are ad hoc signed. To build the helper from source, run `./build-app.sh` and `./build-report.sh`.

For local replay, place reviewed reports under distinct names in `native/Tests/Compatibility/reports/` and enter the `native/` directory. Reports are ignored by Git. Run `./test-compatibility.sh` to replay the reported values through the MQTT encoder offline. Inspect empty groups and missing sensors separately. Successful replay confirms serialization of the available readings only.

Prioritize a desktop mini without Hyper-Threading, a dual-fan 15-inch Pro and an iMac with discrete graphics. Compare idle and sustained-load samples against an independent instrument on each hardware family before claiming frequency accuracy. Record the OS build and repeat after major OS updates.
