import Foundation
import Network
import Security
import TelemetryCore

struct Broker: Codable, Equatable {
    var host = "127.0.0.1"
    var port = "1883"
    var tls = false
    var username = ""
    var prefix = "mac/monitor/swift"
    var discovery = false
    var selection: Set<String>?
    func allows(_ key: String) -> Bool { selection?.contains(key) ?? true }
    var account: String { "\(tls ? "tls" : "tcp")://\(host):\(port)/\(username)" }
    func validate(_ password: String) throws {
        guard !host.isEmpty, host.utf8.count <= 253,
              host.allSatisfy({ $0.isLetter || $0.isNumber || ".-:".contains($0) }),
              let n = UInt16(port), n > 0 else { throw MQTTError("Enter a host without a URL scheme and a port from 1 to 65535.") }
        guard !prefix.isEmpty, prefix.utf8.count < 512,
              prefix.split(separator: "/", omittingEmptySubsequences: false).allSatisfy({ !$0.isEmpty }),
              !prefix.contains(where: { "+#\0".contains($0) || $0.isWhitespace }) else {
            throw MQTTError("Use a topic prefix without spaces, wildcards or empty levels.")
        }
        guard password.isEmpty || !username.isEmpty else { throw MQTTError("Enter a username for this password.") }
        guard username.utf8.count < 65536, !username.contains("\0"), password.utf8.count < 65536 else {
            throw MQTTError("Invalid MQTT credentials.")
        }
    }
}

struct MQTTError: LocalizedError {
    let reason: String
    init(_ reason: String) { self.reason = reason }
    var errorDescription: String? { reason }
}

enum Vault {
    static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.michel.MacTelemetry.Volumes.MQTT",
         kSecAttrAccount as String: account]
    }
    static func read(_ account: String) throws -> String {
        var q = query(account)
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let d = item as? Data else { throw MQTTError("Keychain read failed (\(status)).") }
        return String(decoding: d, as: UTF8.self)
    }
    static func save(_ password: String, for account: String) throws {
        var q = query(account)
        let status: OSStatus
        if password.isEmpty {
            status = SecItemDelete(q as CFDictionary)
            if status == errSecItemNotFound { return }
        } else {
            let data = [kSecValueData as String: Data(password.utf8)]
            let updated = SecItemUpdate(q as CFDictionary, data as CFDictionary)
            if updated == errSecItemNotFound {
                q.merge(data) { _, value in value }
                q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                status = SecItemAdd(q as CFDictionary, nil)
            } else { status = updated }
        }
        guard status == errSecSuccess else { throw MQTTError("Keychain save failed (\(status)).") }
    }
}

struct Publication {
    let topic: String
    let body: Data
    var retained = false
    static func sensorHint(_ key: String) -> String {
        switch key {
        case "gpu_temp": return "TPCD · Intel Platform Controller Hub (chipset)"
        case "package_temp": return "TCSA · CPU System Agent (memory and I/O control)"
        default: return metrics[key]?.0 ?? key
        }
    }
    static let metrics = catalog(logical: CPUFrequency.logicalCount)
    static func catalog(logical:Int) -> [String:(String,String,String)] {
        var entries: [String: (String,String,String)] = [
        "cpu_util": ("CPU usage","%",""), "cpu_freq": ("Active CPU frequency","MHz","frequency"),
        "cpu_package_temp": ("CPU sensor","°C","temperature"), "core1_temp": ("Core 1","°C","temperature"),
        "core2_temp": ("Core 2","°C","temperature"), "gpu_temp": ("Chipset","°C","temperature"),
        "package_temp": ("CPU System Agent","°C","temperature"), "fan_speed": ("Fan speed","rpm",""),
        "thread_low_mhz": ("Lowest thread average","MHz","frequency"),
        "thread_high_mhz": ("Highest thread average","MHz","frequency"),
        "cpu_base_pct": ("CPU frequency vs base","%",""),
        "core_peak_c": ("Hottest core","°C","temperature"),
        "core_mean_c": ("Average core temperature","°C","temperature"),
        "battery_pct": ("Battery level","%","battery"),
        "charge_target_pct": ("Charging target","%",""),
        "fan_pct": ("Fan speed vs maximum","%",""),
        "fan2_pct": ("Fan 2 speed vs maximum","%",""),
        "processor_power": ("Processor power","W","power")
        ]
        for i in 3...6 { entries["core\(i)_temp"] = ("Core \(i)","°C","temperature") }
        entries["fan2_speed"] = ("Fan 2","rpm","")
        for i in 0..<logical {
            entries[CPUFrequency.key(i)] = ("Logical CPU \(i) frequency","MHz","frequency")
        }
        return entries
    }
    static let cpuKeys = ["cpu_util","cpu_freq","thread_low_mhz","thread_high_mhz","cpu_base_pct"] + (0..<CPUFrequency.logicalCount).map(CPUFrequency.key)
    static let thermalKeys = ["cpu_package_temp","core1_temp","core2_temp","gpu_temp","package_temp","fan_speed","processor_power","core3_temp","core4_temp","core5_temp","core6_temp","fan2_speed","core_peak_c","core_mean_c","fan_pct","fan2_pct","battery_pct","charge_target_pct"]
    static func suffix(for drive:Drive) -> String {
        drive.path == "/Volumes/External SSD" ? "external_ssd_free_gb" : "drives/" + drive.key + "/free_gb"
    }
    static func messages(_ config: Broker, _ source: Collector, _ input: [String: Double],
                         interval: Int, device: String, drives:[Drive] = [], logical:Int = CPUFrequency.logicalCount) throws -> [Publication] {
        let metadata = logical == CPUFrequency.logicalCount ? metrics : catalog(logical:logical)
        let allowed: Set<String>
        switch source {
        case .powerlog: allowed = Set(metadata.keys).subtracting(thermalKeys)
        case .smc: allowed = Set(thermalKeys)
        case .ssd: allowed = Set(drives.map(\.key))
        }
        let values = input.filter { allowed.contains($0.key) && config.allows($0.key) && $0.value.isFinite }
        guard !values.isEmpty else { return [] }
        var result = [Publication]()
        func discover(_ key:String, _ metadata:(String,String,String), topic:String) throws {
            guard config.discovery else { return }
            let (name,unit,kind) = metadata
            var info: [String:Any] = ["name":name, "unique_id":device+"_"+key, "state_topic":topic,
                "unit_of_measurement":unit, "state_class":"measurement", "expire_after":max(15, interval * 3),
                "device":["identifiers":[device], "name":"Mac Telemetry (Swift)", "manufacturer":"Apple"]]
            if !kind.isEmpty { info["device_class"] = kind }
            if source != .ssd { info["value_template"] = "{{ value_json.\(key) | default(none) }}" }
            result.append(Publication(topic:"homeassistant/sensor/\(device)/\(key)/config",
                body:try JSONSerialization.data(withJSONObject:info, options:.sortedKeys),retained:true))
        }
        if source == .ssd {
            for drive in drives {
                guard let gb = values[drive.key] else { continue }
                let topic = config.prefix + "/" + suffix(for:drive)
                try discover(drive.key,(drive.name+" free","GB","data_size"),topic:topic)
                let payload = String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),gb)
                result.append(Publication(topic:topic,body:Data(payload.utf8)))
            }
        } else {
            let topic = config.prefix + (source == .smc ? "/smc_data" : "/powerlog")
            for key in values.keys.sorted() {
                if let info = metadata[key] { try discover(key,info,topic:topic) }
            }
            result.append(Publication(topic:topic,body:try JSONSerialization.data(withJSONObject:values,options:.sortedKeys)))
        }
        return result
    }
}

// One clean MQTT 3.1.1 session per batch. Only CONNACK and PUBACK are expected.
// All mutable transport state is confined to this connection's serial queue.
final class MQTTSession: @unchecked Sendable {
    private let queue = DispatchQueue(label:"local.telemetry.mqtt")
    private var socket: NWConnection?
    private var completion: ((Result<Void,Error>) -> Void)?
    private var messages = [Publication]()
    private var index = 0
    private var cancelled = false
    private static func word(_ n: Int) -> Data { Data([UInt8(n >> 8),UInt8(n & 255)]) }
    private static func field(_ string: String) -> Data { word(string.utf8.count) + Data(string.utf8) }
    private static func packet(_ header: UInt8, _ body: Data) -> Data {
        var n = body.count
        var data = Data([header])
        repeat {
            let digit = UInt8(n % 128)
            n /= 128
            data.append(n > 0 ? digit | 128 : digit)
        } while n > 0
        return data + body
    }

    func run(_ broker: Broker, password: String, messages: [Publication]) async throws {
        try broker.validate(password)
        guard let port = UInt16(broker.port).flatMap({ NWEndpoint.Port(rawValue:$0) }) else { throw MQTTError("Invalid port") }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void,Error>) in
            queue.async {
                if self.cancelled { continuation.resume(throwing: CancellationError()); return }
                self.completion = { continuation.resume(with:$0) }
                self.messages = messages
                let connection = NWConnection(host:NWEndpoint.Host(broker.host),port:port,using:broker.tls ? .tls : .tcp)
                self.socket = connection
                connection.stateUpdateHandler = { [weak self] state in
                    guard let self, self.completion != nil else { return }
                    switch state {
                    case .ready:
                        var flags: UInt8 = 2
                        var payload = Self.field("swift" + UUID().uuidString.replacingOccurrences(of:"-",with:"").prefix(16))
                        if !broker.username.isEmpty { flags |= 128; payload += Self.field(broker.username) }
                        if !password.isEmpty { flags |= 64; payload += Self.field(password) }
                        let body = Self.field("MQTT") + Data([4,flags,0,30]) + payload
                        self.send(Self.packet(0x10,body), expecting: 0)
                    case .failed(let error), .waiting(let error): self.finish(.failure(error))
                    case .cancelled: self.finish(.failure(CancellationError()))
                    default: break
                    }
                }
                self.queue.asyncAfter(deadline:.now()+12) { [weak self] in self?.finish(.failure(MQTTError("Broker timed out."))) }
                connection.start(queue:self.queue)
            }
        }
    }

    func cancel() {
        queue.async { self.cancelled = true; self.finish(.failure(CancellationError())) }
    }
    private func finish(_ result: Result<Void,Error>) {
        guard let done = completion else { return }
        completion = nil
        socket?.stateUpdateHandler = nil
        socket?.cancel()
        socket = nil
        done(result)
    }
    private func send(_ bytes: Data, expecting id: Int) {
        socket?.send(content:bytes, completion:.contentProcessed { [weak self] error in
            guard let self else { return }
            if let error { self.finish(.failure(error)); return }
            self.socket?.receive(minimumIncompleteLength:4,maximumLength:4) { [weak self] data,_,_,error in
                guard let self else { return }
                if let error { self.finish(.failure(error)); return }
                guard let data, data.count == 4 else { self.finish(.failure(MQTTError("Broker closed the connection."))); return }
                if id == 0, data.prefix(3) == Data([32,2,0]), let code = data.last, code != 0 {
                    let reasons = [1:"Unsupported MQTT protocol",2:"Client ID rejected",3:"Broker unavailable",4:"Invalid credentials",5:"Not authorized"]
                    self.finish(.failure(MQTTError(reasons[Int(code)] ?? "Connection refused"))); return
                }
                let expected = id == 0 ? Data([32,2,0,0]) : Data([64,2]) + Self.word(id)
                guard data == expected else { self.finish(.failure(MQTTError("Unexpected broker acknowledgement."))); return }
                self.publishNext()
            }
        })
    }
    private func publishNext() {
        guard index < messages.count else {
            socket?.send(content:Data([224,0]),completion:.contentProcessed { [weak self] _ in self?.finish(.success(())) })
            return
        }
        let message = messages[index]
        index += 1
        let body = Self.field(message.topic) + Self.word(index) + message.body
        send(Self.packet(message.retained ? 0x33 : 0x32,body), expecting:index)
    }
}
