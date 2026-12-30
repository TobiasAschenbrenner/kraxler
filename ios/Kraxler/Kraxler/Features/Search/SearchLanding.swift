import CoreLocation
import SwiftUI

struct SearchLanding: View {
    private enum Page: Hashable { case areas, recents }

    let repository: ClimbingRepository
    let history: SearchHistory
    let preferences: ProfilePreferences
    let ticked: Set<String>
    let location: CLLocation?
    @Binding var path: NavigationPath
    let dismissKeyboard: () -> Void
    let open: (SearchSelection) -> Void
    let closeCard: () -> Void

    @State private var catalog: SearchDiscovery?
    @State private var loadedScope: ClimbingRepository.SearchScope?
    @State private var failed = false
    @State private var retry = 0
    @State private var removed: [SearchHistory.Visit] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mapCardActions) private var actions
    @Environment(\.mapCardWidth) private var cardWidth

    private struct Request: Equatable {
        let revision: Int
        let hasLocation: Bool
        let retry: Int
        let preferences: ProfilePreferences
        let ticked: Set<String>
    }

    var body: some View {
        let scope = repository.searchScope
        let request = Request(revision: repository.connectionRevision, hasLocation: location != nil,
                              retry: retry, preferences: preferences, ticked: ticked)
        ZStack {
            if let catalog, loadedScope == scope {
                loaded(catalog)
            } else if failed {
                retryButton
            } else {
                RouteListPlaceholder(label: "Loading areas…")
            }
        }
        .overlay(alignment: .bottom) { undoToast }
        .navigationDestination(for: Page.self) { page in
            if let catalog, loadedScope == scope {
                details(page, catalog: catalog)
                    .overlay(alignment: .bottom) { undoToast }
                    .cardPageBackground()
                    .searchPageControls()
                    .toolbar(.hidden, for: .navigationBar)
            }
        }
        // Never keep a list of online-only areas visible after going offline.
        .onChange(of: scope) {
            catalog = nil
            loadedScope = nil
            if !path.isEmpty { path = NavigationPath() }
        }
        .task(id: request) {
            failed = false
            let refreshing = loadedScope == scope && catalog != nil
            @MainActor func show(_ result: SearchDiscovery) {
                guard !Task.isCancelled, request.revision == repository.connectionRevision else { return }
                catalog = result
                loadedScope = scope
            }
            do {
                let result = try await repository.discovery(
                    near: location, preferences: preferences, excluding: ticked
                ) { preview in
                    // On return, keep the full list until the new suggestions are ready.
                    if !refreshing { show(preview) }
                }
                show(result)
            } catch {
                guard !Task.isCancelled, request.revision == repository.connectionRevision else { return }
                failed = true
            }
        }
    }

    private var retryButton: some View {
        Button("Try Again") { retry += 1 }
            .buttonStyle(KraxlerPillButtonStyle())
            .accessibilityLabel("Reload suggestions")
    }

    private func areaTitle(_ catalog: SearchDiscovery) -> LocalizedStringKey {
        catalog.source == .offline ? "Downloaded Areas"
            : catalog.areas.first?.metres == nil ? "Suggested Areas" : "Nearby Areas"
    }

    private func loaded(_ catalog: SearchDiscovery) -> some View {
        let recents = catalog.recents(history.visits)
        return ScrollView {
            VStack(alignment: .leading, spacing: KraxlerDesign.sectionGroupSpacing) {
                if !catalog.areas.isEmpty {
                    section(areaTitle(catalog), destination: .areas) {
                        SearchAreaStrip(areas: catalog.nearbyAreas, select: selectArea)
                    }
                }
                if !recents.isEmpty {
                    section("Recents", destination: .recents) {
                        recentPages(Array(recents.prefix(SearchHistory.previewLimit)))
                    }
                }
                if !catalog.suggestions.isEmpty {
                    section("Suggested Routes") {
                        SearchRows(items: catalog.suggestions) { item in
                            Button {
                                if let route = item.route {
                                    history.record(route: route, parentID: item.area?.id)
                                }
                                open(.route(item))
                            } label: {
                                DiscoveryRow(route: item)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("suggested-route-\(item.id)")
                        }
                    }
                }
                if failed {
                    retryButton.frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, KraxlerDesign.pagePadding)
            .padding(.top, KraxlerDesign.cardContentGap)
            .padding(.bottom, KraxlerDesign.sectionGroupSpacing)
        }
        .scrollDismissesKeyboard(.interactively)
        .cardScrolling()
    }

    @ViewBuilder
    private func details(_ page: Page, catalog: SearchDiscovery) -> some View {
        switch page {
        case .areas:
            detail(areaTitle(catalog)) {
                let list = catalog.source == .offline ? catalog.areas : catalog.nearbyAreas
                LazyVStack(spacing: 0) {
                    ForEach(list) { area in
                        Button { selectArea(area.area) } label: {
                            DiscoveryRow(area: area)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("all-areas-\(area.id)")
                        if area.id != list.last?.id { Divider().padding(.leading, 80) }
                    }
                }
                .background {
                    CardSectionFill(\.group)
                        .clipShape(.rect(cornerRadius: KraxlerDesign.cardRadius))
                }
            }
        case .recents:
            let recents = catalog.recents(history.visits)
            detail("Recents") {
                historyGroup("This Week", items: recents.filter { $0.visit.isThisWeek() }, all: recents)
                historyGroup("Older", items: recents.filter { !$0.visit.isThisWeek() }, all: recents)
            }
        }
    }

    private func selectArea(_ area: ClimbingArea) {
        history.record(area: area, fromMap: false)
        open(.area(area))
    }

    private func section(_ title: LocalizedStringKey, destination: Page? = nil,
                         @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: KraxlerDesign.sectionHeadingGap) {
            if let destination {
                Button {
                    dismissKeyboard()
                    actions?.expand()
                    path.append(destination)
                } label: {
                    HStack(spacing: 6) {
                        Text(title).foregroundStyle(.secondary)
                        Image(systemName: "chevron.forward")
                            .font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .font(.headline)
                    .padding(.horizontal, 8)
                    .contentShape(Rectangle().inset(by: -8))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(destination == .areas ? "search-all-areas" : "search-all-recents")
            } else {
                Text(title)
                    .foregroundStyle(.secondary)
                    .font(.headline)
                    .padding(.leading, 8)
                    .accessibilityAddTraits(.isHeader)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detail(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        ScrollView {
            VStack(spacing: KraxlerDesign.sectionGroupSpacing) { content() }
                .padding(.horizontal, KraxlerDesign.pagePadding)
                .padding(.top, KraxlerDesign.cardContentGap)
                .padding(.bottom, removed.isEmpty ? 24 : 72)
        }
        .cardScrolling()
        .scrollingCardHeader {
            CardDetailHeader(title: title, backID: "search-discovery-back", close: CardCloseButton(action: closeCard))
        }
        .cardBackNavigation()
    }

    @ViewBuilder
    private func recentPages(_ recents: [SearchDiscovery.Recent]) -> some View {
        if recents.count <= 3 {
            recentRows(recents, total: recents.count)
        } else {
            // Each page fills a fixed viewport, including the last page.
            // Peeking at the neighbors outside it keeps paging independent
            // of the card's changing margins during a vertical drag.
            let gap: CGFloat = 10
            let inset = KraxlerDesign.pagePadding + KraxlerDesign.halfCardInset / 2
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(0..<((recents.count + 2) / 3), id: \.self) { index in
                        recentRows(Array(recents.dropFirst(index * 3).prefix(3)), total: recents.count)
                            .padding(.horizontal, gap / 2)
                            .containerRelativeFrame(.horizontal)
                    }
                }
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .frame(width: cardWidth.map { max(1, $0 - 2 * inset + gap) })
            .frame(minWidth: 0, maxWidth: .infinity)
            .environment(\.isScrollEnabled, true)
        }
    }

    @ViewBuilder
    private func historyGroup(_ title: LocalizedStringKey, items: [SearchDiscovery.Recent],
                              all: [SearchDiscovery.Recent]) -> some View {
        if !items.isEmpty {
            VStack(spacing: 4) {
                HStack {
                    Text(title).font(.headline).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Clear") {
                        removed = items.map(\.visit)
                        remove(items, total: all.count)
                    }
                    .frame(minHeight: 44)
                    .tint(KraxlerDesign.accent)
                    .accessibilityLabel(Text("Clear \(Text(title))"))
                }
                .padding(.horizontal, 8)
                recentRows(items, total: all.count)
            }
        }
    }

    private func recentRows(_ items: [SearchDiscovery.Recent], total: Int) -> some View {
        SearchRows(items: items) { item in
            HStack(spacing: 0) {
                Button {
                    history.revisit(item.visit)
                    switch item.destination {
                    case .area(let area): open(.area(area.area))
                    case .route(let route): open(.route(route))
                    }
                } label: {
                    DiscoveryRow(recent: item)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("recent-\(item.identifier)")
                Button { remove([item], total: total) } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 4)
                .accessibilityLabel("Remove \(item.name) from Recents")
                .accessibilityIdentifier("remove-recent-\(item.identifier)")
            }
        }
    }

    private func remove(_ items: [SearchDiscovery.Recent], total: Int) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) {
            history.remove(Set(items.map(\.id)))
            if items.count == total && !path.isEmpty { path.removeLast() }
        }
    }

    @ViewBuilder
    private var undoToast: some View {
        if !removed.isEmpty {
            undoMessage
                .task(id: removed) {
                    do { try await Task.sleep(for: .seconds(5)) } catch { return }
                    removed = []
                }
        }
    }

    private var undoMessage: some View {
        HStack(spacing: 18) {
            Text(removed.count == 1 ? "1 item cleared" : "\(removed.count) items cleared")
            Button("Undo") {
                history.restore(removed)
                removed = []
            }
            .fontWeight(.semibold)
            .tint(KraxlerDesign.accent)
            .accessibilityIdentifier("search-undo-clear")
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: .capsule)
        .padding(.bottom, 12)
    }
}
