import Foundation
import Combine
import TelemetryCore

extension Collector {
    var title: String {
        switch self {
        case .powerlog: return "CPU activity"
        case .smc: return "Temps & battery"
        case .ssd: return "Drives"
        }
    }
    var symbol: String {
        switch self {
        case .powerlog: return "cpu"
        case .smc: return "thermometer.medium"
        case .ssd: return "externaldrive"
        }
    }
    var intervals: [Int] { [1,2,3,5,10,15,20,30,45,60,90,120,180,240,300,450,600] }
}

enum MenuMetric: String, CaseIterable {
    case icon, usage, temperature, fan, power

    var title: String {
        switch self {
        case .icon: return "Icon only"
        case .usage: return "CPU usage"
        case .temperature: return "CPU temperature"
        case .fan: return "Fan speed"
        case .power: return "CPU power"
        }
    }
    var key: String {
        switch self {
        case .icon: return ""
        case .usage: return "cpu_util"
        case .temperature: return "cpu_package_temp"
        case .fan: return "fan_speed"
        case .power: return "processor_power"
        }
    }
    var source: Collector { self == .usage ? .powerlog : .smc }
    func display(_ value: Double?) -> String {
        guard self != .icon, let value, value.isFinite else { return "" }
        let digits = self == .power ? 1 : 0
        let n = value.formatted(.number.precision(.fractionLength(digits)).grouping(.never))
        switch self {
        case .usage: return n + "%"
        case .temperature: return n + "°C"
        case .fan: return n + " rpm"
        case .power: return n + " W"
        case .icon: return ""
        }
    }
}

struct Trends {
    private(set) var samples: [String: [Double]] = [:]
    mutating func record(_ source: Collector, _ values: [String: Double]) {
        for metric in [MenuMetric.usage, .temperature, .fan] where metric.source == source {
            let key = metric.key
            guard let value = values[key], value.isFinite else {
                samples[key] = nil
                continue
            }
            samples[key] = Array(((samples[key] ?? []) + [value]).suffix(30))
        }
    }
}

struct Reading {
    let values: [String: Double]
    let error: String?
    let time: Date
    init(_ source: Collector, drives:[Drive]) {
        if source == .ssd {
            values = Drive.freeSpace(drives, mounted:Drive.mounted())
            error = nil
        } else {
            let record = source.collect()
            values = record["sample"] as? [String: Double] ?? [:]
            error = record["error"] as? String
        }
        time = Date()
    }
}

@MainActor
final class Monitor: ObservableObject {
    let publisher: PublisherModel
    let defaults: UserDefaults
    @Published private(set) var drives: [Drive]
    @Published private(set) var readings: [Collector: Reading] = [:]
    @Published private(set) var periods: [Collector:Int]
    @Published private(set) var seenSMC = Set<String>()
    static func temperatureKeys(for sensors: Set<String>) -> [String] {
        Publication.thermalKeys.filter {
            sensors.contains($0) && $0.hasSuffix("_temp") && $0 != "cpu_package_temp"
        }
    }
    var thermalKeys:[String] {
        if seenSMC.isEmpty { return Publication.thermalKeys }
        return Publication.thermalKeys.filter { seenSMC.contains($0) }
    }
    @Published var monitorOnLaunch: Bool {
        didSet { defaults.set(monitorOnLaunch, forKey: "monitor.onLaunch") }
    }
    func applyLaunchSettings() {
        publisher.applyLaunchSettings()
        if monitorOnLaunch && !running { toggle() }
    }
    @Published private(set) var running = false
    @Published private(set) var trends = Trends()
    @Published var startHidden: Bool {
        didSet { defaults.set(startHidden, forKey: "window.startHidden") }
    }
    @Published var menuMetric: MenuMetric {
        didSet { defaults.set(menuMetric.rawValue, forKey: "menu.metric") }
    }
    var menuValue: String {
        guard running else { return "" }
        return menuMetric.display(readings[menuMetric.source]?.values[menuMetric.key])
    }
    func didWake() {
        guard running else { return }
        for source in enabled { invalidate(source) }
        readings.removeAll()
        trends = Trends()
        schedule()
    }
    @Published private var tasks = [Collector:Task<Void,Never>]()
    private var generation = [Collector:Int]()
    private var due = [Collector:TimeInterval]()
    private var wake: Task<Void,Never>?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    var busy:Bool { !tasks.isEmpty }
    var enabled:[Collector] { Collector.allCases.filter { periods[$0,default:0]>0 && ($0 != .ssd || !drives.isEmpty) } }
    var status:String { running ? "Monitoring" : busy ? "Reading…" : readings.isEmpty ? "Ready" : "Paused" }

    init(defaults:UserDefaults = .standard) {
        self.defaults = defaults
        startHidden = defaults.bool(forKey: "window.startHidden")
        menuMetric = MenuMetric(rawValue: defaults.string(forKey: "menu.metric") ?? "") ?? .icon
        monitorOnLaunch = defaults.bool(forKey: "monitor.onLaunch")
        publisher = PublisherModel(defaults:defaults)
        drives = defaults.data(forKey:"storage.volumes").flatMap { try? JSONDecoder().decode([Drive].self,from:$0) } ?? Drive.initial(Drive.mounted())
        periods = Dictionary(uniqueKeysWithValues:Collector.allCases.map { source in
            let saved = defaults.object(forKey:"interval."+source.rawValue) as? Int
            return (source,saved.flatMap { (0...600).contains($0) ? $0 : nil } ?? Int(source.interval))
        })
        publisher.updateDrives(drives)
    }
    func select(_ drive:Drive, _ on:Bool) {
        guard on != drives.contains(where: { $0.id == drive.id }) else { return }
        if on { drives.append(drive) } else { drives.removeAll { $0.id == drive.id } }
        defaults.set(try? JSONEncoder().encode(drives),forKey:"storage.volumes")
        publisher.updateDrives(drives)
        invalidate(.ssd)
        readings[.ssd] = nil
        if enabled.isEmpty { running = false }
        if !running && enabled.contains(.ssd) && tasks[.ssd] == nil { sample(.ssd) }
        schedule()
    }

    private func invalidate(_ source:Collector) {
        generation[source,default:0] += 1
        publisher.remove(source)
        due[source] = nil
    }
    func setPeriod(_ source: Collector, _ value: Int) {
        guard (0...600).contains(value), value != periods[source] else { return }
        periods[source] = value
        defaults.set(value,forKey:"interval."+source.rawValue)
        invalidate(source)
        if value == 0 {
            readings[source] = nil
            trends.record(source, [:])
        }
        if enabled.isEmpty { running = false }
        schedule()
    }
    func toggle() {
        guard !enabled.isEmpty else { return }
        running.toggle()
        if running { due.removeAll(); readings.removeAll(); trends = Trends() }
        schedule()
    }
    func refresh() {
        guard !busy else { return }
        for source in enabled { sample(source) }
        schedule()
    }
    private func schedule() {
        wake?.cancel()
        wake = nil
        guard running else { return }
        for source in enabled where tasks[source] == nil && due[source,default:0] <= now { sample(source) }
        guard let next = enabled.filter({ tasks[$0] == nil }).compactMap({ due[$0] }).min() else { return }
        let delay = max(0.01,next-now)
        wake = Task { [weak self] in
            do { try await Task.sleep(for:.seconds(delay)) } catch { return }
            self?.schedule()
        }
    }
    private func sample(_ source:Collector) {
        guard tasks[source] == nil else { return }
        let token = generation[source,default:0]
        let selection = drives
        due[source] = now + Double(periods[source] ?? 60)
        tasks[source] = Task {
            let reading = await Task.detached(priority:.utility) { Reading(source,drives:selection) }.value
            tasks[source] = nil
            if token == generation[source,default:0] && enabled.contains(source) {
                if source == .smc { seenSMC.formUnion(reading.values.keys) }
                readings[source] = reading
                if source != .ssd { trends.record(source, reading.values) }
                publisher.submit([(source,reading)],periods:periods)
            } else if source == .ssd && !running && enabled.contains(.ssd) {
                sample(.ssd)
            }
            schedule()
        }
    }
}
