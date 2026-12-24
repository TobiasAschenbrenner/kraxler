import Foundation
import Observation

/// One queue per signed-in session. Only the newest choice for a route matters.
@MainActor
@Observable
final class LibrarySyncQueue {
    private(set) var edits: [String: PendingRouteEdit]
    private(set) var failed = false
    private var worker: Task<Void, Never>?
    var isSyncing: Bool { worker != nil }
    private var retryRequested = false

    init(edits: [String: PendingRouteEdit] = [:]) {
        self.edits = edits
    }

    func replace(_ edit: PendingRouteEdit?, for routeID: String) {
        edits[routeID] = edit
    }

    func sync(
        using client: APIClient,
        canSend: @escaping () -> Bool,
        confirm: @escaping (PendingRouteEdit, PersonalRouteState) -> Bool
    ) async {
        guard !edits.isEmpty, canSend() else { return }
        if let worker {
            retryRequested = true
            await worker.value
            return
        }
        // The queue owns this task. Dismissing a view or changing networks
        // must not cancel a write that is already on its way.
        let task = Task {
            await drain(using: client, canSend: canSend, confirm: confirm)
            worker = nil
        }
        worker = task
        await task.value
    }

    private func drain(
        using client: APIClient,
        canSend: () -> Bool,
        confirm: (PendingRouteEdit, PersonalRouteState) -> Bool
    ) async {
        // A failing route must neither block other edits nor cause a busy loop.
        var attempted = Set<UUID>()
        repeat {
            retryRequested = false
            attempted.removeAll()
            while canSend(), !Task.isCancelled,
                  let edit = edits.values.first(where: { !attempted.contains($0.version) }) {
                let id = edit.route.id
                attempted.insert(edit.version)
                do {
                    let result = try await edit.send(using: client) {
                        canSend() && self.edits[id]?.version == edit.version
                    }
                    guard canSend(), edits[id]?.version == edit.version else { continue }
                    edits[id] = nil
                    if !confirm(edit, result) { edits[id] = edit }
                } catch {
                    // Keep the durable edit until a retry confirms it.
                    continue
                }
            }
        } while retryRequested && canSend() && !Task.isCancelled
        failed = !edits.isEmpty && canSend()
    }
}
