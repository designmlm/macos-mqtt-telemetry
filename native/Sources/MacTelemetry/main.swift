import Foundation
import TelemetryCore

let args = Array(CommandLine.arguments.dropFirst())
let duration: Int
if args == ["--once"] { duration = 0 }
else if args.count == 2, args[0] == "--seconds", let seconds = Int(args[1]), seconds > 0 {
    duration = seconds
} else {
    FileHandle.standardError.write(Data("Usage: MacTelemetry --once | --seconds N\n".utf8))
    exit(64)
}
let start = ProcessInfo.processInfo.systemUptime
var next = Dictionary(uniqueKeysWithValues: Collector.allCases.map { ($0, start) })
var failed = false
repeat {
    for source in Collector.allCases {
        let now = ProcessInfo.processInfo.systemUptime
        guard let due = next[source], now >= due else { continue }
        next[source] = due + source.interval * (floor((now - due) / source.interval) + 1)
        let record = source.collect()
        if record["error"] != nil { failed = true }
        let json = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        FileHandle.standardOutput.write(json + Data([10]))
    }
    let wake = min(start + Double(duration), next.values.min()!)
    Thread.sleep(forTimeInterval: max(0, wake - ProcessInfo.processInfo.systemUptime))
} while ProcessInfo.processInfo.systemUptime - start < Double(duration)
exit(failed ? 1 : 0)
