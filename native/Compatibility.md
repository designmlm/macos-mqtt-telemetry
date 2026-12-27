# Intel compatibility · 0.5.2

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

Sources include [Apple’s 2018 Pro announcement](https://www.apple.com/newsroom/2018/07/apple-updates-macbook-pro-with-faster-performance-and-new-features-for-pros/), [Apple’s mini announcement](https://www.apple.com/newsroom/2018/10/new-mac-mini-packs-a-huge-punch/), [Apple’s platform list](https://www.niap-ccevs.org/MMO/Product/st_vid11347-agd.pdf#page=8), [EveryMac’s Air](https://everymac.com/systems/apple/macbook-air/specs/macbook-air-core-i5-1.6-13-retina-display-late-2018-specs.html), [13-inch Pro](https://everymac.com/systems/apple/macbook_pro/all-intel-macbook-pro-13-inch.html), [mini](https://everymac.com/ultimate-mac-lookup/?identify=Macmini8%2C1) and [iMac configurations](https://www.macobserver.com/columns-opinions/intel-cpus-in-apples-2019-imacs-chart/).

## What the tests establish

Run `./build-app.sh` then `./test-compatibility.sh` on a development Mac. Each profile supplies an artificial reference rate and thread count. The tests exercise counter arithmetic, incomplete pairs, selected sensor decoding paths and MQTT payload generation. One and two fan fixtures are exercised for each CPU. These are deliberately synthetic, including the sensor keys. Actual measurements use the host reference clock. The nominal speed from the CSV is never substituted for a live reading.

SMC probes are independent. The app attempts TC0P, TC1C through TC6C, TCSA, TPCD, PCPT, F0Ac and F1Ac. A missing or invalid sensor cannot suppress valid peers. A dash indicates missing data. SMC codes can represent different physical locations across models. The original Core 1 and Core 2 labels correspond to TC1C and TC2C. Additional temperature channels use their raw codes. Fan speed is F0Ac. This list is deliberately limited and may miss other keys.

IOReport is a private macOS interface. Missing counter pairs suppress the aggregate frequency while valid threads and independent CPU usage can still be displayed. An idle thread is omitted. Software tests cannot establish the reference clock accuracy, actual counter availability, sensor meaning or OS compatibility on a different Mac.

## Collect evidence without shipping a Mac

On an Intel Mac, extract the tools ZIP and run this command from the extracted folder with a normal user account.

```sh
./CompatibilityReport > report.json
```

The optional helper takes three samples, then exits. It records model identifier, OS version, CPU model, topology, reference frequency and detected CPU and SMC readings. It omits serial numbers, hostnames, volume names and credentials. It never connects to MQTT or uploads anything. Inspect the JSON before sharing. The local executables are ad hoc signed. To build the helper from source, run `./build-app.sh` and `./build-report.sh`.

For local replay, place reviewed reports under distinct names in `native/Tests/Compatibility/reports/` and enter the `native/` directory. Reports are ignored by Git. Run `./test-compatibility.sh` to replay the reported values through the MQTT encoder offline. Inspect empty groups and missing sensors separately. Successful replay confirms serialization of the available readings only.

Prioritize a desktop mini without Hyper-Threading, a dual-fan 15-inch Pro and an iMac with discrete graphics. Compare idle and sustained-load samples against an independent instrument on each hardware family before claiming frequency accuracy. Record the OS build and repeat after major OS updates.
