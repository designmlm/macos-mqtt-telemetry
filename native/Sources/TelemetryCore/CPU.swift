import AppleCounters
import Foundation

package struct Ticks {
    let busy, idle: UInt64
    package init(busy: UInt64, idle: UInt64) { self.busy = busy; self.idle = idle }

    static func read() -> Ticks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let (user, system, idle, nice) = info.cpu_ticks
        return Ticks(busy: UInt64(user) + UInt64(system) + UInt64(nice), idle: UInt64(idle))
    }

    package func utilization(since old: Ticks) -> Double? {
        guard busy >= old.busy, idle >= old.idle else { return nil }
        let active = busy - old.busy
        let total = active + (idle - old.idle)
        return total == 0 ? nil : 100 * Double(active) / Double(total)
    }
}

public enum CPUFrequency {
    public static let logicalCount = ProcessInfo.processInfo.processorCount
    public static func key(_ i: Int) -> String { "logical_\(i)_mhz" }
    static func referenceMHz() -> Double {
        var hz: UInt64 = 0
        var size = MemoryLayout.size(ofValue: hz)
        guard sysctlbyname("machdep.tsc.frequency",&hz,&size,nil,0) == 0 else { return 0 }
        return Double(hz) / 1e6
    }

    static let baseMHz: Double = {
        var hz: UInt64 = 0
        var size = MemoryLayout.size(ofValue: hz)
        guard sysctlbyname("hw.cpufrequency", &hz, &size, nil, 0) == 0 else { return 0 }
        return Double(hz) / 1e6
    }()

    package static func summarized(_ values: [String:Double], baseMHz: Double) -> [String:Double] {
        // Only summarize complete samples. Idle threads have no active frequency.
        guard let active = values["cpu_freq"], active.isFinite, active > 0 else { return values }
        var result = values
        let rates = values.compactMap { key, value in
            key.hasPrefix("logical_") && key.hasSuffix("_mhz") && value.isFinite && value > 0 ? value : nil
        }
        result["thread_low_mhz"] = rates.min()
        result["thread_high_mhz"] = rates.max()
        if baseMHz.isFinite && baseMHz > 0 {
            result["cpu_base_pct"] = active / baseMHz * 100
        }
        return result
    }

    package struct Snapshot {
        let a, m: [UInt64]
        package init(_ a: [UInt64], _ m: [UInt64]) { self.a = a; self.m = m }
        static func read(_ handle: OpaquePointer?) -> Snapshot? {
            guard let handle else { return nil }
            var a = Array(repeating: UInt64.max,count:logicalCount), m = a
            guard cpu_report_read(handle,&a,&m) != 0 else { return nil }
            return Snapshot(a,m)
        }
    }

    // Only active intervals contribute to the average. An idle thread has no frequency.
    package static func values(_ first: Snapshot, _ last: Snapshot, scale: Double) -> [String:Double] {
        let n = first.a.count
        guard scale.isFinite, scale > 0, n > 0, first.m.count == n,
              last.a.count == n, last.m.count == n else { return [:] }
        var a = 0.0, m = 0.0, values = [String:Double]()
        var complete = true
        for i in 0..<n {
            guard first.a[i] != .max, first.m[i] != .max, last.a[i] != .max, last.m[i] != .max,
                  last.a[i] >= first.a[i], last.m[i] >= first.m[i] else { complete = false; continue }
            let da = Double(last.a[i] - first.a[i]), dm = Double(last.m[i] - first.m[i])
            if da == 0 && dm == 0 { continue }
            guard da > 0, dm > 0 else { complete = false; continue }
            let rate = scale * da / dm
            guard rate.isFinite, rate > 0, rate <= 10000 else { complete = false; continue }
            values[key(i)] = rate
            a += da
            m += dm
        }
        if complete && m > 0 { values["cpu_freq"] = scale * a / m }
        return values
    }
}

func cpuSample() throws -> [String:Double] {
    let scale = CPUFrequency.referenceMHz()
    let handle = scale > 0 ? cpu_report_open(Int32(CPUFrequency.logicalCount)) : nil
    defer { cpu_report_close(handle) }
    let first = CPUFrequency.Snapshot.read(handle)
    let old = Ticks.read()
    Thread.sleep(forTimeInterval: 1)
    let new = Ticks.read()
    let last = CPUFrequency.Snapshot.read(handle)
    var values = [String:Double]()
    if let old, let new, let usage = new.utilization(since: old) { values["cpu_util"] = usage }
    if let first, let last { values.merge(CPUFrequency.values(first,last,scale:scale)) { _, v in v } }
    guard !values.isEmpty else { throw Failure("No CPU counters available") }
    return CPUFrequency.summarized(values, baseMHz: CPUFrequency.baseMHz)
}
