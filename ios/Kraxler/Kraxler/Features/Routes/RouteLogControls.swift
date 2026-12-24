import SwiftUI

struct RouteLogControls: View {
    let route: ClimbingRoute
    let store: PersonalRoutesStore
    let areaName: String?
    let climbingAreaID: String?
    let localTopo: URL?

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
        .overlay(alignment: .topTrailing) {
            if store.hasPendingEdit(for: route.id) {
                Image(systemName: store.syncFailed ? "exclamationmark.icloud.fill" : "icloud.and.arrow.up.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(store.syncFailed ? "Sync failed. Retry in Library." : "Waiting to sync")
                    .accessibilityIdentifier("route-pending-sync")
                    .allowsHitTesting(false)
            }
        }
        .task(id: authSession.account?.id) { await loadStatus() }
        .fullScreenCover(item: $stamp) { stamp in
            SummitStampView(stamp: stamp, undo: undoTick, done: { present(nil) })
                .presentationBackground(.clear)
        }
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
                present(SummitStamp(route: route, area: name, localTopo: localTopo, tickedAt: confirmed.tickedAt))
            }
        } catch is CancellationError {
            return
        } catch {
            errorMessage = "Your library could not be updated."
        }
    }

    private func undoTick() async throws {
        let confirmed = try await update(saved: state.isSaved, ticked: false)
        guard !confirmed.isTicked else { throw APIClientError.invalidResponse }
        present(nil)
    }

    private func update(saved: Bool, ticked: Bool) async throws -> PersonalRouteState {
        try await store.update(
            route: route, areaName: areaName, climbingAreaID: climbingAreaID,
            isSaved: saved, isTicked: ticked
        )
    }

    private func present(_ value: SummitStamp?) {
        // The stamp handles its own animation, including Reduce Motion.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { stamp = value }
    }
}
