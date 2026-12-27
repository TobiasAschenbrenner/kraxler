import Observation

/// Keep one upload in flight across both steps. Back can change the next submission
/// while the server is still processing the first one.
@MainActor
@Observable
final class OnboardingProfileSave {
    private var saved: UserProfile
    private var submitted: UserProfile
    private var pending: Task<Void, Never>?
    private(set) var failed = false

    init(initial: UserProfile) {
        saved = initial
        submitted = initial
    }

    func submit(_ update: UserProfile, save: @escaping (UserProfile) async throws -> Void) {
        submitted = update
        failed = false
        guard pending == nil, submitted != saved else { return }
        pending = Task {
            defer { pending = nil }
            while submitted != saved, !Task.isCancelled {
                let snapshot = submitted
                var payload = snapshot
                // A nil photo keeps the uploaded avatar on a name-only edit.
                if snapshot.avatarBase64 == saved.avatarBase64 { payload.avatarBase64 = nil }
                do {
                    try await save(payload)
                    saved = snapshot
                } catch {
                    if submitted == snapshot {
                        failed = true
                        return
                    }
                }
            }
        }
    }

    func waitForSave() async -> Bool {
        await pending?.value
        return submitted == saved
    }

    func cancel() {
        pending?.cancel()
    }
}
