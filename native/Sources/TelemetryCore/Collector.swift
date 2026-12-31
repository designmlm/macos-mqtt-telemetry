import Foundation
import IOKit.ps

package enum Battery {
    package static func level(_ info: [String: Any]) -> Double? {
        guard info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              info[kIOPSIsPresentKey] as? Bool != false,
              let current = info[kIOPSCurrentCapacityKey] as? Int,
              let maximum = info[kIOPSMaxCapacityKey] as? Int,
              maximum > 0, (0...maximum).contains(current) else { return nil }
        return (100 * Double(current) / Double(maximum)).rounded()
    }

    static func sample() -> Double? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            if let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
               let value = level(info) { return value }
        }
        return nil
    }
}

public enum Collector: String, CaseIterable {
    case powerlog, smc, ssd
    public var interval: Double {
        switch self { case .powerlog: return 60; case .smc: return 30; case .ssd: return 600 }
    }

    package static func availableGB(_ mount: String) throws -> Double {
        var fs = statfs()
        guard statfs(mount, &fs) == 0 else { throw Failure("Cannot read \(mount)") }
        let name = withUnsafeBytes(of: fs.f_mntonname) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        guard name == mount else { throw Failure("Volume not mounted: \(mount)") }
        return (Double(fs.f_bavail) * Double(fs.f_bsize) / 1e7).rounded(.toNearestOrEven) / 100
    }

    public func collect() -> [String: Any] {
        var record: [String: Any] = ["collector": rawValue]
        do {
            switch self {
            case .smc:
                var values = [String: Double]()
                do { values = try SMC.sample() }
                catch { record["error"] = String(describing: error) }
                values["battery_pct"] = Battery.sample()
                if !values.isEmpty { record["sample"] = values }
            case .ssd:
                let mounts = Drive.mounted()
                let values = Drive.freeSpace(Drive.initial(mounts), mounted: mounts)
                guard let gb = values.values.first else { throw Failure("No local drive available") }
                record["sample"] = gb
            case .powerlog:
                let values = try cpuSample()
                record["sample"] = values
                if values["cpu_freq"] == nil {
                    record["error"] = "Complete CPU frequency unavailable. Showing valid readings only."
                } else if values["cpu_util"] == nil {
                    record["error"] = "CPU usage unavailable for this sample."
                }
            }
        } catch { record["error"] = String(describing: error) }
        return record
    }
}
