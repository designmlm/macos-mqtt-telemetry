import Foundation
import CryptoKit

public struct Drive: Codable, Identifiable, Hashable {
    public let id: String
    public let name: String
    public let path: String
    public var key: String { "disk_" + id }
    public static func mounted() -> [Drive] {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeUUIDStringKey, .volumeIsLocalKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys),
                                                        options: [.skipHiddenVolumes]) ?? []
        var seen = Set<String>()
        return ([URL(fileURLWithPath:"/")] + urls).compactMap { url -> Drive? in
            let path = url.path
            guard path == "/" || path.hasPrefix("/Volumes/"),
                  let info = try? url.resourceValues(forKeys: keys), info.volumeIsLocal == true else { return nil }
            let identity = info.volumeUUIDString ?? path
            let id = SHA256.hash(data: Data(identity.utf8)).prefix(8).map { String(format:"%02x",$0) }.joined()
            guard seen.insert(id).inserted else { return nil }
            return Drive(id:id,name:info.volumeName ?? url.lastPathComponent,path:path)
        }
    }
    public static func initial(_ mounts: [Drive]) -> [Drive] {
        if let legacy = mounts.first(where: { $0.path == "/Volumes/External SSD" }) { return [legacy] }
        return Array(mounts.prefix(1))
    }
    public static func freeSpace(_ selected:[Drive], mounted:[Drive]) -> [String:Double] {
        var result = [String:Double]()
        for drive in selected {
            guard let match = mounted.first(where: { $0.id == drive.id }),
                  let gb = try? Collector.availableGB(match.path) else { continue }
            result[drive.key] = gb
        }
        return result
    }
}
