import SwiftUI

struct RouteLogControls: View {
    let route: ClimbingRoute
    let store: PersonalRoutesStore
    let areaName: String?
    let climbingAreaID: String?
    let illustration: String

    @Environment(AuthSession.self) private var authSession
    @State private var isLoading = true
    @State private var isUpdating = false
    @State private var errorMessage: String?
    @State private var stamp: SummitStamp?

    private var state: PersonalRouteState {
        store.cachedState(for: route.id) ?? .empty(routeID: route.id)
    }

    var body: some View {
        PersonalRouteActions(
            state: state,
            isUpdating: isLoading || isUpdating,
            errorMessage: errorMessage,
            onSave: { await change(.bookmark) },
            onTick: { await change(.tick) }
        )
        .task(id: authSession.account?.id) { await loadStatus() }
        .preference(key: SummitStampPreference.self, value: stamp.map { tick in
            SummitStampView(stamp: tick, undo: undoTick, done: { stamp = nil })
        })
    }

    private func loadStatus() async {
        guard let id = authSession.account?.id else { return }
        store.selectAccount(id)
        isLoading = true
        defer { isLoading = false }
        do {
            _ = try await store.state(for: route.id)
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            errorMessage = "Your route status could not be loaded."
        }
    }

    private enum Action { case bookmark, tick }

    private func change(_ action: Action) async {
        guard !isLoading, !isUpdating, authSession.isAuthenticated else { return }
        isUpdating = true
        defer { isUpdating = false }
        do {
            // Read both flags together. A failed initial read must never
            // cause a later tick to overwrite an existing bookmark.
            let previous = try await store.state(for: route.id)
            let saved = action == .bookmark ? !previous.isSaved : previous.isSaved
            let ticked = action == .tick ? !previous.isTicked : previous.isTicked
            let confirmed = try await update(saved: saved, ticked: ticked)
            errorMessage = nil
            if action == .tick, !previous.isTicked, confirmed.isTicked {
                let name = areaName ?? store.routes.first { $0.id == route.id }?.areaName
                stamp = SummitStamp(route: route, area: name, illustration: illustration, tickedAt: confirmed.tickedAt)
            }
        } catch is CancellationError {
            return
        } catch {
            errorMessage = store.cacheFailed ? "Couldn’t save on this device." : "Couldn’t update Library."
        }
    }

    private func undoTick() async throws {
        let confirmed = try await update(saved: state.isSaved, ticked: false)
        guard !confirmed.isTicked else { throw APIClientError.invalidResponse }
        stamp = nil
    }

    private func update(saved: Bool, ticked: Bool) async throws -> PersonalRouteState {
        try await store.update(
            route: route, areaName: areaName, climbingAreaID: climbingAreaID,
            isSaved: saved, isTicked: ticked
        )
    }
}
