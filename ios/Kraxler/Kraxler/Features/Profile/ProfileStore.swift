import Foundation
import Observation

/// One instance per authenticated account, shared by setup, the map avatar and Profile.
@MainActor
@Observable
final class ProfileStore {
    let searchHistory: SearchHistory
    var value: UserProfile?
    private(set) var loadFailed = false
    private(set) var preferences: ClimbingPreferences
    private let accountID: String
    private let defaults: UserDefaults
    private static func pendingKey(_ id: String) -> String { "pendingPreferences.\(id)" }
    private var pendingKey: String { Self.pendingKey(accountID) }
    private(set) var supportsAccountDeletion = false

    static func erasePreferences(for id: String, from defaults: UserDefaults) {
        SearchHistory.erase(for: id, from: defaults)
        ClimbingPreferences.remove(for: id, from: defaults)
        defaults.removeObject(forKey: pendingKey(id))
    }

    private var supportsPreferences = false
    private var syncing = false
    private var editRevision = 0

    init(accountID: String, defaults: UserDefaults = .standard) {
        self.accountID = accountID
        searchHistory = SearchHistory(accountID: accountID, defaults: defaults)
        self.defaults = defaults
        preferences = ClimbingPreferences.load(for: accountID, from: defaults)
        // The last offline edit takes precedence over the last synced choices.
        if let pending { preferences = ClimbingPreferences(pending) }
    }

    func load(using apiClient: APIClient) async {
        let revision = editRevision
        let canRestore = pending == nil
        let initialValue = value
        loadFailed = false
        do {
            let response = try await apiClient.forAccount(accountID).userProfile()
            let profile = response.data
            try Task.checkCancellation()
            supportsAccountDeletion = response.supportsAccountDeletion == true
            supportsPreferences = response.supportsPreferences == true
            if value == initialValue { value = profile }
            if let remote = profile.preferences, canRestore, revision == editRevision {
                let restored = ClimbingPreferences(remote)
                try restored.save(for: accountID, in: defaults)
                preferences = restored
            }
            await syncPreferences(using: apiClient)
        } catch {
            if !Task.isCancelled { loadFailed = true }
        }
    }

    private var pending: ProfilePreferences? {
        guard let data = defaults.data(forKey: pendingKey) else { return nil }
        return try? JSONDecoder().decode(ProfilePreferences.self, from: data)
    }

    func save(_ changes: ClimbingPreferences, onboarding: ProfilePreferences.Outcome? = nil) throws {
        let payload = changes.payload(onboarding: onboarding ?? pending?.onboarding)
        defaults.set(try JSONEncoder().encode(payload), forKey: pendingKey)
        editRevision += 1
        preferences = changes
    }

    // Save locally first. Retry on reconnect or launch, including during a staged server rollout.
    func syncPreferences(using apiClient: APIClient) async {
        guard supportsPreferences, !syncing else { return }
        syncing = true
        defer { syncing = false }
        while let update = pending, !Task.isCancelled {
            do {
                try await apiClient.forAccount(accountID).updatePreferences(update)
                try Task.checkCancellation()
                if pending == update {
                    // Persist the confirmed copy before removing the queued edit.
                    try ClimbingPreferences(update).save(for: accountID, in: defaults)
                    defaults.removeObject(forKey: pendingKey)
                }
            } catch {
                return
            }
        }
    }
}
