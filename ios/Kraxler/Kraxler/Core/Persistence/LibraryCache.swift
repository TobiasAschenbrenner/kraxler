import Foundation
import SwiftData

/// Personal data has its own lifecycle, independent of shared area downloads.
@Model
final class LibraryRecord {
    @Attribute(.unique) var accountID: String
    var payload: Data

    init(accountID: String, payload: Data) {
        self.accountID = accountID
        self.payload = payload
    }
}

struct LibrarySnapshot: Codable {
    var routes: [PersonalRoute]
    var hasCompleteList: Bool
    // Older snapshots contain only the list. Both are saved in one transaction.
    var pending: [String: PendingRouteEdit]? = nil
}

@MainActor
struct LibraryCache {
    private let container: ModelContainer

    init(container: ModelContainer) {
        self.container = container
    }

    func read(for accountID: String) throws -> LibrarySnapshot? {
        let context = ModelContext(container)
        guard let record = try record(for: accountID, in: context) else { return nil }
        return try JSONDecoder().decode(LibrarySnapshot.self, from: record.payload)
    }

    func write(_ snapshot: LibrarySnapshot, for accountID: String) throws {
        let payload = try JSONEncoder().encode(snapshot)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        if let existing = try record(for: accountID, in: context) {
            existing.payload = payload
        } else {
            context.insert(LibraryRecord(accountID: accountID, payload: payload))
        }
        try context.save()
    }

    func remove(for accountID: String) throws {
        let context = ModelContext(container)
        guard let record = try record(for: accountID, in: context) else { return }
        context.delete(record)
        try context.save()
    }

    private func record(for id: String, in context: ModelContext) throws -> LibraryRecord? {
        var request = FetchDescriptor<LibraryRecord>(predicate: #Predicate { $0.accountID == id })
        request.fetchLimit = 1
        return try context.fetch(request).first
    }
}
