import Foundation
import Combine
import TelemetryCore

@MainActor
final class PublisherModel: ObservableObject {
    @Published private(set) var config: Broker
    @Published private(set) var enabled = false
    @Published private(set) var sending = false
    @Published private(set) var lastSent: Date?
    @Published private(set) var issue: String?
    @Published var publishOnLaunch: Bool {
        didSet { defaults.set(publishOnLaunch, forKey: "mqtt.onLaunch") }
    }
    @Published private(set) var hasSavedBroker: Bool
    private var password = ""
    private let defaults: UserDefaults
    private let device: String
    private var session: MQTTSession?
    private var pending: [Collector:([String:Double],Int)] = [:]
    private var retry: Task<Void,Never>?
    private var failures = 0
    private var drives: [Drive] = []
    private var announced: [String:(Data,Date)] = [:]
    private var revisions: [Collector:Int] = [:]
    func updateDrives(_ current: [Drive]) {
        drives = current
        remove(.ssd)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey:"mqtt.broker").flatMap { try? JSONDecoder().decode(Broker.self,from:$0) }
        config = saved ?? Broker()
        hasSavedBroker = saved != nil
        publishOnLaunch = saved != nil && defaults.bool(forKey: "mqtt.onLaunch")
        device = defaults.string(forKey:"mqtt.device") ?? "mac_swift_" + UUID().uuidString.prefix(8).lowercased()
    }
    var status: String {
        if !enabled { return issue == nil ? "Local only" : "MQTT offline" }
        if issue != nil { return "MQTT retry" }
        if sending { return "Sending…" }
        return lastSent == nil ? "MQTT ready" : "MQTT sent"
    }
    func savedPassword() throws -> String {
        if config.username.isEmpty { return "" }
        return try Vault.read(config.account)
    }
    func applyLaunchSettings() {
        guard publishOnLaunch && hasSavedBroker else { return }
        do {
            let secret = try savedPassword()
            try config.validate(secret)
            password = secret
            enabled = true
        } catch {
            issue = "MQTT did not start. " + error.localizedDescription
        }
    }
    func save(_ broker: Broker, password: String, enabled: Bool) throws {
        try broker.validate(password)
        let data = try JSONEncoder().encode(broker)
        if !broker.username.isEmpty { try Vault.save(password,for:broker.account) }
        stop()
        defaults.set(data,forKey:"mqtt.broker")
        defaults.set(device,forKey:"mqtt.device")
        if config.account != broker.account { publishOnLaunch = false }
        hasSavedBroker = true
        config = broker
        self.password = enabled ? password : ""
        self.enabled = enabled
        lastSent = nil
    }
    func stop() {
        enabled = false
        session?.cancel()
        session = nil
        password = ""
        pending.removeAll()
        announced.removeAll()
        retry?.cancel()
        retry = nil
        failures = 0
        issue = nil
        sending = false
    }
    func remove(_ source: Collector) {
        revisions[source,default:0] += 1
        pending[source] = nil
        if enabled && pending.isEmpty { retry?.cancel(); retry = nil; issue = nil; failures = 0 }
    }
    func retryNow() {
        guard issue != nil else { return }
        if !enabled {
            issue = nil
            applyLaunchSettings()
            return
        }
        retry?.cancel()
        retry = nil
        issue = nil
        drain()
    }
    func submit(_ batch: [(Collector,Reading)], periods: [Collector:Int]) {
        guard enabled else { return }
        for (source,reading) in batch {
            let selected = reading.values.filter { config.allows($0.key) }
            if selected.isEmpty { pending[source] = nil; continue }
            pending[source] = (selected, periods[source] ?? Int(source.interval))
        }
        drain()
    }
    private func drain() {
        guard enabled, !pending.isEmpty, session == nil, retry == nil else { return }
        let batch = pending
        let original = revisions
        pending.removeAll()
        let client = MQTTSession()
        session = client
        sending = true
        Task {
            guard session === client else { return }
            do {
                let packets = try batch.flatMap { source, sample -> [Publication] in
                    guard original[source] == revisions[source] else { return [] }
                    return try Publication.messages(config, source, sample.0, interval:sample.1, device:device, drives:drives)
                }.filter { packet in
                    guard packet.retained, let (data,stamp) = announced[packet.topic] else { return true }
                    return data != packet.body || Date().timeIntervalSince(stamp) >= 600
                }
                if packets.isEmpty { sending = false; session = nil; drain(); return }
                try await client.run(config,password:password,messages:packets)
                guard session === client else { return }
                for packet in packets where packet.retained { announced[packet.topic] = (packet.body,Date()) }
                lastSent = Date()
                failures = 0
                issue = nil
                sending = false
                session = nil
                drain()
            } catch {
                guard session === client else { return }
                pending.merge(batch.filter { original[$0.key] == revisions[$0.key] }) { newest,_ in newest }
                announced.removeAll()
                if pending.isEmpty { session = nil; sending = false; return }
                failures = min(failures+1, 5)
                let seconds = min(60, 5 << (failures-1))
                issue = error.localizedDescription + " Retrying automatically."
                session = nil
                sending = false
                retry = Task { [weak self] in
                    do { try await Task.sleep(for:.seconds(seconds)) } catch { return }
                    self?.retry = nil
                    self?.drain()
                }
            }
        }
    }
}
