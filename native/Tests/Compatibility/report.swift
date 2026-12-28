import Foundation
import TelemetryCore

// Print only the allowlisted model, OS and hardware metrics. No disk, network or identity data.
func sysText(_ key:String) -> String {
    var bytes = [CChar](repeating:0,count:256)
    var size = bytes.count
    guard sysctlbyname(key,&bytes,&size,nil,0) == 0 else { return "unknown" }
    return String(cString:bytes)
}
func sysNumber(_ key:String) -> UInt64 {
    var value:UInt64 = 0
    var size = MemoryLayout.size(ofValue:value)
    guard sysctlbyname(key,&value,&size,nil,0) == 0 else { return 0 }
    return value
}
@main
struct Report {
    static func main() throws {
        var samples = [[String:Any]]()
        for _ in 0..<3 {
            var pair = [String:Any]()
            for group in [Collector.powerlog,.smc] {
                let reading = group.collect()
                pair[group.rawValue] = reading["sample"] as? [String:Double] ?? [:]
            }
            samples.append(pair)
        }
        let info:[String:Any] = ["version":"0.5.4","model":sysText("hw.model"),
           "macOS":sysText("kern.osproductversion"),"cpu":sysText("machdep.cpu.brand_string"),
           "physical":sysNumber("hw.physicalcpu"),"logical":CPUFrequency.logicalCount,
           "referenceHz":sysNumber("machdep.tsc.frequency"),"samples":samples]
        let data = try JSONSerialization.data(withJSONObject:info,options:[.prettyPrinted,.sortedKeys])
        FileHandle.standardOutput.write(data + Data([10]))
    }
}
