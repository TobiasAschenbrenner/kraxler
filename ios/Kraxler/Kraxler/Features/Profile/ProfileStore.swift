import Foundation
import Observation

/// Shared by the map avatar and the profile card for the signed-in account.
@MainActor
@Observable
final class ProfileStore {
    var value: UserProfile?
    private(set) var loadFailed = false

    func load(using apiClient: APIClient) async {
        loadFailed = false
        do {
            let profile = try await apiClient.userProfile()
            try Task.checkCancellation()
            value = profile
        } catch {
            if !Task.isCancelled { loadFailed = true }
        }
    }
}
