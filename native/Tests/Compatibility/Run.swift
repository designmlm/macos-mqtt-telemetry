import Foundation
import TelemetryCore

@main
struct Matrix {
    static func main() throws {
        struct Report:Decodable {
            let model:String
            let logical:Int
            let samples:[[String:[String:Double]]]
        }
        let folder = URL(fileURLWithPath:"Tests/Compatibility/reports",isDirectory:true)
        for url in try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil) where url.pathExtension == "json" {
            let report = try JSONDecoder().decode(Report.self,from:Data(contentsOf:url))
            precondition((1...128).contains(report.logical) && !report.samples.isEmpty)
            var config = Broker()
            config.discovery = true
            for sample in report.samples {
                for group in [Collector.powerlog,.smc] {
                    let values = sample[group.rawValue]!
                    let packets = try Publication.messages(config,group,values,interval:30,device:"test",logical:report.logical)
                    if values.isEmpty { precondition(packets.isEmpty); continue }
                    precondition(packets.count == values.count+1)
                    let payload = try JSONDecoder().decode([String:Double].self,from:packets.last!.body)
                    precondition(values == payload)
                }
            }
            print("Replayed",report.samples.count,"samples from",report.model)
        }
        let csv = try String(contentsOfFile:"Tests/Compatibility/profiles.csv",encoding:.utf8)
        var ids = Set<String>(), layouts = Set<String>()
        var broker = Broker()
        broker.discovery = true
        for line in csv.split(separator:"\n").dropFirst() {
            let row = line.split(separator:",")
            let cores = Int(row[2])!, n = Int(row[3])!, scale = Double(row[4])!
            precondition(ids.insert(String(row[1])).inserted)
            layouts.insert("\(cores)/\(n)")
            let zeros = [UInt64](repeating:0,count:n)
            let first = CPUFrequency.Snapshot(zeros,zeros)
            let m = (1...n).map { UInt64($0*100) }
            var a = m.map { $0/2 }
            func evaluate() -> [String:Double] {
                CPUFrequency.values(first,.init(a,m),scale:scale)
            }
            let values = CPUFrequency.summarized(evaluate(), baseMHz: scale)
            precondition(values["thread_low_mhz"] == scale/2 && values["thread_high_mhz"] == scale/2 && values["cpu_base_pct"] == 50)
            precondition(values.count == n+4 && values["cpu_freq"] == scale/2)
            let batch = try Publication.messages(broker,.powerlog,values,interval:1,device:"test",logical:n)
            precondition(batch.count == n+5 && Set(batch.map(\.topic)).count == batch.count)
            for i in 0..<n {
                let key = CPUFrequency.key(i)
                precondition(values[key] == scale/2 && batch.contains { $0.topic.hasSuffix("/\(key)/config") })
            }
            a[n-1] = .max
            let partial = evaluate()
            precondition(partial.count == n-1 && partial["cpu_freq"] == nil && partial[CPUFrequency.key(n-1)] == nil)
            let partialBatch = try Publication.messages(broker,.powerlog,partial,interval:1,device:"test",logical:n)
            precondition(partialBatch.count == n && !partialBatch.contains { $0.topic.hasSuffix("/cpu_freq/config") })
            // Two synthetic fan layouts, independent of actual model-specific keys.
            for fans in 1...2 {
                var mock = ["F0Ac":2000.0,"TC0P":60.0,"TPCD":Double.nan,"PCPT":-1.0]
                if fans == 2 { mock["F1Ac"] = 2400 }
                for i in 1...cores { mock["TC\(i)C"] = Double(60+i) }
                let sensors = SMC.collect { key in
                    guard let value = mock[key] else { throw CocoaError(.fileReadUnknown) }
                    return value
                }
                precondition(sensors.count == cores+fans+3 && sensors["gpu_temp"] == nil && sensors["processor_power"] == nil)
                let packets = try Publication.messages(broker,.smc,sensors,interval:30,device:"test")
                precondition(packets.count == sensors.count+1)
                let state = try JSONDecoder().decode([String:Double].self,from:packets.last!.body)
                precondition(state == sensors)
            }
            print(row[1],cores,n,"passed")
        }
        precondition(ids.count == 17 && layouts == ["2/4","4/4","4/8","6/6","6/12"])
        precondition(SMC.collect { _ in throw CocoaError(.fileReadUnknown) }.isEmpty)
        print("17 CPU profiles, 5 layouts and 34 synthetic sensor configurations passed")
    }
}
