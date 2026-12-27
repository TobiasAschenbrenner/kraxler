import CryptoKit
import Foundation

/// Only the last confirmed name, thumbnail and fingerprints belong on disk.
struct OfflineProfileStore {
    struct Record: Codable {
        let owner: Data
        let displayName: String?
        let photo: Data?
        let jpeg: Data?
    }

    let directory: URL
    // Keep the previous path and keys so existing photo-only records still work offline.
    private var file: URL { directory.appending(path: "thumbnail") }

    func read(for accountID: String) -> Record? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        guard let record = try? PropertyListDecoder().decode(Record.self, from: data),
              record.owner == fingerprint(accountID) else {
            remove()
            return nil
        }
        return record
    }

    func write(displayName: String?, thumbnail: (key: Data, jpeg: Data)?, for accountID: String) {
        guard displayName != nil || thumbnail != nil else {
            remove()
            return
        }
        do {
            var folder = directory
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            let record = Record(owner: fingerprint(accountID), displayName: displayName,
                                photo: thumbnail?.key, jpeg: thumbnail?.jpeg)
            let data = try PropertyListEncoder().encode(record)
            try data.write(to: file, options: [.atomic, .completeFileProtection])
        } catch {
            // A failed replacement must never restore a previous name or photo.
            remove()
        }
    }

    func remove() {
        try? FileManager.default.removeItem(at: file)
    }

    private func fingerprint(_ id: String) -> Data {
        Data(SHA256.hash(data: Data(id.utf8)))
    }
}
