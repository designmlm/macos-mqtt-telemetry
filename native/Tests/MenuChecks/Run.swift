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
        precondition(!m.startHidden && m.menuMetric == .icon && m.menuValue.isEmpty)
        m.startHidden = true
        m.menuMetric = .temperature
        precondition(MenuMetric.usage.display(42.2) == "42%")
        precondition(MenuMetric.temperature.display(62) == "62°C")
        precondition(MenuMetric.fan.display(1250) == "1250 rpm")
        precondition(MenuMetric.power.display(nil).isEmpty && MenuMetric.icon.display(55).isEmpty)
        var trends = Trends()
        for i in 0...34 { trends.record(.powerlog, ["cpu_util": Double(i)]) }
        precondition(trends.samples["cpu_util"] == (5...34).map { Double($0) })
        trends.record(.smc, ["cpu_package_temp": 72, "fan_speed": 3000])
        trends.record(.smc, ["cpu_package_temp": 73])
        precondition(trends.samples["cpu_package_temp"] == [72, 73])
        precondition(trends.samples["fan_speed"] == nil && trends.samples["cpu_util"]?.count == 30)
        let sensors: Set<String> = ["processor_power", "cpu_package_temp", "fan_speed", "fan2_speed", "core1_temp", "gpu_temp"]
        precondition(Monitor.temperatureKeys(for: sensors) == ["core1_temp", "gpu_temp"])
        precondition(Monitor.temperatureKeys(for: []).isEmpty)
        precondition(m.thermalKeys.contains("processor_power") && m.thermalKeys.contains("battery_pct") && m.thermalKeys.contains("charge_target_pct") && Collector.smc.title == "Temps & battery")
        m.applyLaunchSettings()
        precondition(!m.running && !m.busy && !m.publisher.enabled)
        precondition(!m.publisher.hasSavedBroker && !m.publisher.publishOnLaunch && !m.monitorOnLaunch)
        precondition(Publication.metrics["gpu_temp"]?.0 == "Chipset")
        precondition(Publication.metrics["package_temp"]?.0 == "CPU System Agent")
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
        m.didWake()
        precondition(m.running && m.readings.isEmpty && m.busy)
        while m.busy && ContinuousClock.now < deadline {
            try await Task.sleep(for:.milliseconds(50))
        }
        precondition(m.readings[.ssd] != nil)
        m.toggle()
        m.didWake()
        precondition(!m.busy && m.readings[.ssd] != nil)
        precondition(stamps.count == 3 && stamps[2].timeIntervalSince(stamps[0]) > 1.7)
        precondition(!m.running)
        var broker = Broker()
        broker.selection = ["cpu_util"]
        try m.publisher.save(broker,password:"",enabled:false)
        let other = Monitor(defaults:db)
        precondition(other.startHidden && other.menuMetric == .temperature)
        precondition(other.drives == m.drives && other.periods == m.periods)
        precondition(other.publisher.config.selection == ["cpu_util"] && !other.publisher.enabled)
        // The only enabled collector is storage, and the broker selects only CPU usage.
        // No samples in these startup checks can reach a broker.
        for (monitoring, publishing) in [(true, false), (false, true), (true, true), (false, false)] {
            m.monitorOnLaunch = monitoring
            m.publisher.publishOnLaunch = publishing
            let launched = Monitor(defaults: db)
            launched.applyLaunchSettings()
            precondition(launched.running == monitoring && launched.publisher.enabled == publishing)
            if launched.running { launched.toggle() }
            launched.publisher.stop()
        }
        m.publisher.publishOnLaunch = true
        broker.host = "localhost"
        try m.publisher.save(broker, password: "", enabled: false)
        precondition(!Monitor(defaults: db).publisher.publishOnLaunch)
        for drive in m.drives { m.select(drive,false) }
        precondition(m.drives.isEmpty && m.enabled.isEmpty)
        // A bad saved configuration must stay visible until the user resolves it.
        broker.port = "invalid"
        db.set(try JSONEncoder().encode(broker), forKey: "mqtt.broker")
        db.set(true, forKey: "mqtt.onLaunch")
        let startup = PublisherModel(defaults: db)
        startup.applyLaunchSettings()
        startup.remove(.ssd)
        precondition(startup.issue != nil && !startup.enabled)
        startup.retryNow()
        precondition(startup.issue != nil && !startup.enabled)
        broker.port = "1883"
        try startup.save(broker, password: "", enabled: false)
        precondition(startup.issue == nil)
        print("Intervals, one-second polling, pause, offline handling and persisted selection passed for",expected.count,"drives")
    }
}
