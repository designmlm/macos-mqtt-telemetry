import Foundation
import TelemetryCore

@main
struct Integration {
    static func main() async throws {
        var config = Broker()
        config.host = "127.0.0.1"
        config.port = CommandLine.arguments[1]
        config.username = "test"
        config.prefix = "test/telemetry"
        config.discovery = true
        let password = "temporary-local-test"
        var invalid = config
        invalid.prefix = "bad/#"
        precondition((try? invalid.validate("")) == nil)
        let rejected = MQTTSession()
        do {
            try await rejected.run(config,password:"wrong",messages:[])
            fatalError("Unauthorized connection succeeded")
        } catch { print("Rejected incorrect credentials") }
        let test = MQTTSession()
        try await test.run(config,password:password,messages:[])
        let n = CPUFrequency.logicalCount
        var cpu = ["cpu_util":13.0,"cpu_freq":1500.0]
        for i in 0..<n { cpu[CPUFrequency.key(i)] = Double(1400+i*50) }
        let partial = try Publication.messages(config,.powerlog,["cpu_util":13],interval:60,device:"swift_test")
        precondition(partial.count == 2 && partial[0].topic.hasSuffix("/cpu_util/config"))
        var disabled = config
        disabled.discovery = false
        let plain = try Publication.messages(disabled,.powerlog,cpu,interval:60,device:"swift_test")
        precondition(plain.count == 1 && !plain[0].retained)
        let drives = try JSONDecoder().decode([Drive].self,from:Data("""
        [{"id":"test1","name":"External SSD","path":"/Volumes/External SSD"},{"id":"test2","name":"System","path":"/"}]
        """.utf8))
        cpu["thread_low_mhz"] = 1400
        cpu["thread_high_mhz"] = Double(1400 + (n-1)*50)
        cpu["cpu_base_pct"] = 93.75
        var subset = config
        subset.selection = ["cpu_util","disk_test2"]
        let filtered = try Publication.messages(subset,.powerlog,cpu,interval:1,device:"swift_test")
        precondition(filtered.count==2 && filtered[0].topic.hasSuffix("/cpu_util/config"))
        let obj = try JSONDecoder().decode([String:Double].self,from:filtered[1].body)
        precondition(obj==["cpu_util":13])
        let noSMC = try Publication.messages(subset,.smc,["fan_speed":2000,"battery_pct":82,"charge_target_pct":70],interval:30,device:"swift_test")
        precondition(noSMC.isEmpty)
        let one = try Publication.messages(subset,.ssd,["disk_test1":100,"disk_test2":200],interval:600,device:"swift_test",drives:drives)
        precondition(one.count == 2 && one.last!.topic.hasSuffix("drives/disk_test2/free_gb"))
        if CommandLine.arguments.contains("--subset") {
            try await MQTTSession().run(config,password:password,messages:filtered + noSMC + one)
            return
        }
        subset.selection = []
        let none = try Publication.messages(subset,.powerlog,cpu,interval:30,device:"swift_test")
        precondition(none.isEmpty)
        let sets: [(Collector,[String:Double])] = [
            (.powerlog,cpu),
            (.smc,["battery_pct":82,"charge_target_pct":70,"core_mean_c":51.5,"core_peak_c":52,"fan_pct":25,"fan_speed":2000,"processor_power":5.5,"core1_temp":51,"core2_temp":52,
                   "cpu_package_temp":53.5,"gpu_temp":50,"package_temp":55]),
            (.ssd,["disk_test1":123.45,"disk_test2":456.78])]
        let batch = try sets.flatMap { try Publication.messages(config,$0.0,$0.1,interval:Int($0.0.interval),device:"swift_test",drives:drives) }
        precondition(batch.count == n+23 && batch.filter(\.retained).count == n+19)
        let client = MQTTSession()
        try await client.run(config,password:password,messages:batch)
        print("Acknowledged \(n+19) configs and 4 state messages")
    }
}
