import Foundation
import IOKit

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ reason: String) { description = reason }
}

package enum SMC {
    package static let keys = ["TC0P":"cpu_package_temp", "TC1C":"core1_temp", "TC2C":"core2_temp",
                       "TCSA":"package_temp", "TPCD":"gpu_temp", "F0Ac":"fan_speed", "PCPT":"processor_power",
                       "F1Ac":"fan2_speed","TC3C":"core3_temp","TC4C":"core4_temp",
                       "TC5C":"core5_temp","TC6C":"core6_temp"]

    package static func collect(probe:(String) throws -> Double) -> [String:Double] {
        var result = [String:Double]()
        for (key,name) in keys {
            guard let x = try? probe(key), x.isFinite else { continue }
            if name.hasSuffix("_temp") && !(0.0...125.0).contains(x) { continue }
            if name.hasSuffix("_speed") && !(0.0...20000.0).contains(x) { continue }
            if name == "processor_power" && !(0.0...500.0).contains(x) { continue }
            result[name] = x
        }
        let cores = (1...6).compactMap { result["core\($0)_temp"] }
        if let hottest = cores.max() {
            result["core_peak_c"] = hottest
            result["core_mean_c"] = cores.reduce(0, +) / Double(cores.count)
        }
        for (sensor, key, output) in [("F0Mx", "fan_speed", "fan_pct"), ("F1Mx", "fan2_speed", "fan2_pct")] {
            guard let rpm = result[key], let limit = try? probe(sensor),
                  limit.isFinite, limit > 0, limit <= 20000 else { continue }
            result[output] = min(100, 100 * rpm / limit)
        }
        return result
    }

    package static func decode(_ type: String, _ bytes: [UInt8]) throws -> Double {
        if type == "flt ", bytes.count == 4 {
            let f = bytes.withUnsafeBytes { Float(bitPattern: $0.loadUnaligned(as: UInt32.self)) }
            guard f.isFinite else { throw Failure("Nonfinite SMC float") }
            return Double(f)
        }
        guard bytes.count == 2 else { throw Failure("Invalid size for \(type)") }
        let value = UInt16(bytes[0]) << 8 | UInt16(bytes[1])
        switch type {
        case "sp78": return Double(Int16(bitPattern: value)) / 256
        case "sp87": return Double(Int16(bitPattern: value)) / 128
        case "fpe2": return Double(value) / 4
        default: throw Failure("Unsupported SMC type \(type)")
        }
    }

    static func sample() throws -> [String: Double] {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { throw Failure("No AppleSMC service") }
        defer { IOObjectRelease(service) }
        var port: io_connect_t = 0
        let status = IOServiceOpen(service, mach_task_self_, 0, &port)
        guard status == KERN_SUCCESS else { throw Failure("AppleSMC open failed: \(status)") }
        defer { IOServiceClose(port) }

        // Intel AppleSMC user client, selector 2. Only read-info and read-bytes.
        func read(_ key: String, size: UInt32? = nil) throws -> [UInt8] {
            var input = [UInt8](repeating: 0, count: 80)
            var output = input
            var length = output.count
            input.replaceSubrange(0..<4, with: key.utf8.reversed())
            input[42] = size == nil ? 9 : 5
            if let size { input[28] = UInt8(size) }
            let rc = IOConnectCallStructMethod(port, 2, &input, input.count, &output, &length)
            guard rc == KERN_SUCCESS, length == 80, output[40] == 0 else {
                throw Failure("SMC read failed for \(key): \(rc), result \(output[40])")
            }
            return output
        }
        var result = collect { key in
            let info = try read(key)
            let n = info.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 28, as: UInt32.self) }
            guard n == 2 || n == 4 else { throw Failure("Unexpected size for \(key)") }
            let type = String(decoding: info[32..<36].reversed(), as: UTF8.self)
            let raw = try read(key, size: n)
            return try decode(type, Array(raw[48..<(48+Int(n))]))
        }
        if let info = try? read("BCLM"),
           info[28..<32].elementsEqual([1, 0, 0, 0]),
           String(decoding: info[32..<36].reversed(), as: UTF8.self) == "ui8 ",
           let raw = try? read("BCLM", size: 1), (1...100).contains(raw[48]) {
            result["charge_target_pct"] = Double(raw[48])
        }
        guard !result.isEmpty else { throw Failure("No supported SMC readings available.") }
        return result
    }
}
