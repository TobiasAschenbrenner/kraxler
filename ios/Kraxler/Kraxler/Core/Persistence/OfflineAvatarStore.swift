import CryptoKit
import Foundation

/// A single, replaceable thumbnail. The account ID and image source are never stored as text.
struct OfflineAvatarStore {
    struct Record: Codable {
        let owner: Data
        let photo: Data
        let jpeg: Data
    }

    let directory: URL
    private var file: URL { directory.appending(path: "thumbnail") }

    func read(for accountID: String) -> Record? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        guard let record = try? PropertyListDecoder().decode(Record.self, from: data),
              record.owner == fingerprint(accountID), record.jpeg.count <= ProfilePhoto.maximumBytes else {
            remove()
            return nil
        }
        return record
    }

    func write(_ jpeg: Data, photo: Data, for accountID: String) {
        do {
            var folder = directory
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            let record = Record(owner: fingerprint(accountID), photo: photo, jpeg: jpeg)
            let data = try PropertyListEncoder().encode(record)
            try data.write(to: file, options: [.atomic, .completeFileProtection])
        } catch {
            // A failed replacement must never restore the previous photo.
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
