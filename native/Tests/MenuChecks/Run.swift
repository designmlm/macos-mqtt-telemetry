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
        let sensors: Set<String> = ["processor_power", "cpu_package_temp", "fan_speed", "fan2_speed", "core1_temp", "gpu_temp"]
        precondition(Monitor.temperatureKeys(for: sensors) == ["core1_temp", "gpu_temp"])
        precondition(Monitor.temperatureKeys(for: []).isEmpty)
        precondition(m.thermalKeys.contains("processor_power") && Collector.smc.title == "Temps")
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
        // A busy CI host may take longer than a fixed sleep to mount and read.
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        var stamps = [Date]()
        while stamps.count < 3 && ContinuousClock.now < deadline {
            if let reading = m.readings[.ssd], reading.time != stamps.last {
                precondition(Set(reading.values.keys) == expected)
                stamps.append(reading.time)
            }
            try await Task.sleep(for:.milliseconds(50))
        }
        m.toggle()
        precondition(stamps.count == 3 && stamps[2].timeIntervalSince(stamps[0]) > 1.7)
        precondition(!m.running)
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
