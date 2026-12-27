import Foundation
import TelemetryCore

@main
struct MenuChecks {
    @MainActor
    static func main() async throws {
        let suite = "test.telemetry." + UUID().uuidString
        let db = UserDefaults(suiteName:suite)!
        defer { db.removePersistentDomain(forName:suite) }
        let m = Monitor(defaults:db)
        precondition(!m.running && !m.busy && !m.publisher.enabled)
        precondition(m.periods == [.smc:30,.powerlog:60,.ssd:600])
        for source in Collector.allCases {
            for value in [1,2,37,599,600,601,-1] {
                m.setPeriod(source,value)
                precondition(m.periods[source] == ((1...600).contains(value) ? value : 600))
            }
            m.setPeriod(source,0)
        }
        m.toggle()
        m.refresh()
        precondition(!m.running && !m.busy)
        let available = Drive.mounted()
        precondition(!available.isEmpty)
        for drive in available.prefix(2) { m.select(drive,true) }
        precondition(Drive.freeSpace(m.drives,mounted:[]).isEmpty)
        let expected = Set(m.drives.map(\.key))
        m.setPeriod(.ssd,1)
        m.toggle()
        try await Task.sleep(for:.milliseconds(400))
        precondition(Set(m.readings[.ssd]!.values.keys) == expected)
        let first = m.readings[.ssd]!.time
        try await Task.sleep(for:.milliseconds(2100))
        m.toggle()
        precondition(m.readings[.ssd]!.time.timeIntervalSince(first) > 1.7)
        var broker = Broker()
        broker.selection = ["cpu_util"]
        try m.publisher.save(broker,password:"",enabled:false)
        let other = Monitor(defaults:db)
        precondition(other.drives == m.drives && other.periods == m.periods)
        precondition(other.publisher.config.selection == ["cpu_util"] && !other.publisher.enabled)
        for drive in m.drives { m.select(drive,false) }
        precondition(m.drives.isEmpty && m.enabled.isEmpty)
        print("Intervals, one-second polling, pause, offline handling and persisted selection passed for",expected.count,"drives")
    }
}
