import Foundation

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
            case .smc: record["sample"] = try SMC.sample()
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
