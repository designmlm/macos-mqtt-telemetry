import Foundation
import IOKit.ps
import TelemetryCore

@main
struct Checks {
    static func main() throws {
        func check(_ actual: Double?, _ expected: Double) {
            guard actual == expected else { fatalError("Expected \(expected), got \(String(describing: actual))") }
        }
        check(try SMC.decode("sp78", [0x42, 0xd0]), 66.8125)
        check(try SMC.decode("sp78", [0xff, 0x80]), -0.5)
        check(try SMC.decode("sp87", [3, 0x10]), 6.125)
        check(try SMC.decode("fpe2", [0x1f, 0x40]), 2000)
        check(try SMC.decode("flt ", [0, 0, 0xfa, 0x44]), 2000)
        precondition((try? SMC.decode("sp78", [0])) == nil)
        precondition((try? SMC.decode("flt ", [0, 0, 0x80, 0x7f])) == nil)
        precondition((try? SMC.decode("bad!", [1,2])) == nil)
        func level(_ current: Int, _ max: Int, _ type: String = kIOPSInternalBatteryType) -> Double? {
            Battery.level([kIOPSTypeKey: type, kIOPSCurrentCapacityKey: current, kIOPSMaxCapacityKey: max])
        }
        check(level(0, 100), 0)
        check(level(2, 3), 67)
        check(level(100, 100), 100)
        precondition(level(1, 0) == nil && level(-1, 100) == nil && level(101, 100) == nil)
        precondition(level(50, 100, "UPS") == nil)
        let old = Ticks(busy: 4, idle: 5)
        check(Ticks(busy: 5, idle: 8).utilization(since: old), 25)
        precondition(old.utilization(since: old) == nil)
        precondition(old.utilization(since: Ticks(busy: 6, idle: 9)) == nil)
        precondition((try? Collector.availableGB("/Volumes")) == nil)
        precondition(Collector.allCases.map(\.interval) == [60, 30, 600])
        print("13 checks passed")
        typealias S = CPUFrequency.Snapshot
        let first = S([100,100],[100,100])
        let last = S([300,400],[200,400])
        let result = CPUFrequency.values(first,last,scale:1600)
        check(result["cpu_freq"],2000)
        check(result["logical_0_mhz"],3200)
        check(result["logical_1_mhz"],1600)
        precondition(result.count == 3)
        let idle = CPUFrequency.values(first,S([100,200],[100,200]),scale:1600)
        precondition(idle == ["cpu_freq":1600,"logical_1_mhz":1600])
        precondition(CPUFrequency.values(first,first,scale:1600).isEmpty)
        precondition(CPUFrequency.values(last,first,scale:1600).isEmpty)
        precondition(CPUFrequency.values(first,S([101,102],[100,101]),scale:1600) == ["logical_1_mhz":3200])
        precondition(CPUFrequency.values(first,S([1],[1]),scale:1600).isEmpty)
        precondition(CPUFrequency.values(first,last,scale:0).isEmpty)
        precondition(CPUFrequency.values(first,last,scale:.nan).isEmpty)
        let stats = CPUFrequency.summarized(result, baseMHz: 1600)
        check(stats["thread_low_mhz"], 1600)
        check(stats["thread_high_mhz"], 3200)
        check(stats["cpu_base_pct"], 125)
        precondition(CPUFrequency.summarized(idle, baseMHz: 0)["cpu_base_pct"] == nil)
        precondition(CPUFrequency.summarized(["logical_0_mhz": 800], baseMHz: 800)["thread_low_mhz"] == nil)
        let mock = ["TC1C": 71.0, "TC2C": 76, "TC3C": 130, "F0Ac": 4000, "F0Mx": 8000, "F1Ac": 8010, "F1Mx": 8000]
        let summary = SMC.collect { mock[$0] ?? .nan }
        check(summary["core_peak_c"], 76)
        check(summary["core_mean_c"], 73.5)
        check(summary["fan_pct"], 50)
        check(summary["fan2_pct"], 100)
        precondition(SMC.collect { $0 == "F0Ac" ? 3000 : 0 }["fan_pct"] == nil)
        print("Native frequency, temperature summaries and fan percentage checks passed")
        try verifyFixture()
    }
}

// Compare the captured seven-key fixture with the display precision of smc -l.
func verifyFixture() throws {
    let path = "Benchmark/smc-fixture.txt"
    let lines = try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n")
    var seen = Set<String>()
    for line in lines {
        let sections = line.components(separatedBy: "  [")
        let key = sections[0].trimmingCharacters(in: .whitespaces)
        let fields = sections[1].components(separatedBy: "]")
        let parts = fields[1].split(separator: " ")
        let raw = parts.dropFirst(2).map { UInt8($0.prefix(2), radix: 16)! }
        let value = try SMC.decode(fields[0], raw)
        let tolerance = key == "F0Ac" ? 0.5 : 0.000501
        precondition(abs(value - Double(parts[0])!) <= tolerance)
        seen.insert(key)
    }
    precondition(seen == Set(["TC0P", "TC1C", "TC2C", "TCSA", "TPCD", "F0Ac", "PCPT"]))
    print("All seven SMC fixture readings matched")
}
