import SwiftUI

struct LibraryScreen: View {
    private enum LibrarySection: String, CaseIterable, Identifiable {
        case saved = "Saved"
        case ticked = "Ticked"

        var id: String { rawValue }
    }

    // Only the initial picker travels with the large title. A picker
    // revealed on a reverse scroll sits below the centered title.
    private enum PickerPosition {
        case withTitle, hidden, belowCompactTitle
    }

    private struct LibraryRequest: Equatable {
        let accountID: String?
        let connectionRevision: Int
    }

    let personalRoutesStore: PersonalRoutesStore
    let climbingRepository: ClimbingRepository
    let closeCard: () -> Void

    @Environment(\.cardSections) private var sections
    @Environment(AuthSession.self) private var authSession
    @Environment(\.isMapCardExpanded) private var expanded
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pickerPosition = PickerPosition.withTitle
    @State private var scrollExtreme: CGFloat = 0
    @State private var selectedSection: LibrarySection = .saved

    var body: some View {
        NavigationStack {
            libraryContent
                .toolbar(.hidden, for: .navigationBar)
                // Keep the detail open even when a change removes its row from this section.
                .navigationDestination(for: PersonalRoute.self, destination: routeDetail)
        }
        .task(id: LibraryRequest(
            accountID: authSession.account?.id,
            connectionRevision: climbingRepository.connectionRevision
        )) {
            personalRoutesStore.selectAccount(authSession.account?.id)
            guard authSession.isAuthenticated else {
                personalRoutesStore.reset()
                return
            }

            await personalRoutesStore.load(force: true)
        }
    }

    private var libraryContent: some View {
        let groups = groupedRoutes
        let compact = expanded && pickerPosition == .hidden && !groups.isEmpty
        return ZStack {
            routeList(groups)
        }
        .scrollingCardHeader(compact: compact, showsMaterial: !groups.isEmpty, centersTitle: true) {
            CardTitleHeader(title: "Library", identifier: "library", closeCard: closeCard)
            if !compact {
                VStack(spacing: 0) {
                    sectionPicker
                    if case .loaded = personalRoutesStore.loadState {
                        LibrarySyncStatus(store: personalRoutesStore)
                    }
                }
                .modifier(CardTitleLift(followsTitle: pickerPosition == .withTitle))
                .transition(.opacity)
            }
        }
        .onChange(of: selectedSection) { resetPicker() }
        .onChange(of: groups.isEmpty) { resetPicker() }
        .onChange(of: expanded) { resetPicker() }
        .cardPageBackground()
    }

    private func resetPicker() {
        pickerPosition = .withTitle
        scrollExtreme = 0
    }

    // Count travel since the last change of direction, not per-frame velocity.
    // A small reversal should reveal the picker, but finger jitter should not.
    private func updatePicker(at offset: CGFloat) {
        guard expanded else { return }
        // Whenever the large title is visible, the picker is back at its
        // starting point too, even if a drag stops just shy of the top.
        let next: PickerPosition
        if offset < CardTitlePosition.handoff {
            scrollExtreme = 0
            guard pickerPosition != .withTitle else { return }
            next = .withTitle
        } else if pickerPosition == .hidden {
            scrollExtreme = max(scrollExtreme, offset)
            guard scrollExtreme - offset >= 14 else { return }
            scrollExtreme = offset
            next = .belowCompactTitle
        } else {
            scrollExtreme = min(scrollExtreme, offset)
            guard offset - scrollExtreme >= CardTitlePosition.handoff else { return }
            scrollExtreme = offset
            next = .hidden
        }
        withAnimation(KraxlerDesign.headerAnimation(compacting: next == .hidden, reduceMotion: reduceMotion)) {
            pickerPosition = next
        }
    }

    private var sectionPicker: some View {
        Picker("Library section", selection: $selectedSection) {
            ForEach(LibrarySection.allCases) { section in
                Text(section.rawValue)
                    .tag(section)
                    .accessibilityIdentifier(
                        "library-\(section.rawValue.lowercased())-section"
                    )
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.bottom, KraxlerDesign.sectionSpacing)
        .accessibilityIdentifier("library-section-picker")
    }

    @ViewBuilder
    private func routeList(_ groups: [LibraryRouteGroup]) -> some View {
        switch personalRoutesStore.loadState {
        case .idle, .loading:
            LibraryLoadingView()

        case .loaded:
            if groups.isEmpty {
                ContentUnavailableView(
                    selectedSection == .saved ? "No saved routes" : "No ticked routes",
                    systemImage: selectedSection == .saved ? "bookmark" : "checkmark.circle"
                )
            } else {
                // Reset only the list's scroll position. Keep the header and
                // its native segmented control mounted through the switch.
                groupedList(groups).id(selectedSection)
            }

        case .failed(let message):
            ContentUnavailableView {
                Label("Library unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") {
                    Task {
                        await personalRoutesStore.load(force: true)
                    }
                }
                .buttonStyle(KraxlerPillButtonStyle())
            }
        }
    }

    private func groupedList(_ groups: [LibraryRouteGroup]) -> some View {
        List {
            ForEach(groups) { group in
                Section(group.areaName) {
                    ForEach(group.routes) { entry in
                        NavigationLink(value: entry) {
                            RouteSummaryRow(
                                route: entry.route,
                                missingDownload: climbingRepository.isOffline
                                    && climbingRepository.downloadedArea(for: entry.id) == nil
                            )
                        }
                        .accessibilityIdentifier("library-route-\(entry.routeId)")
                    }
                }
                .listRowBackground(sections.group)
            }
        }
        .cardScrolling(firstRow: groups.first?.id)
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .cardListBottomEdge()
        .scrollEdgeEffectHidden(for: .bottom)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            // Follow the title through its handoff even on a short list.
            // Ignore bounce past the last row when detecting a reversal.
            let inset = geometry.contentInsets
            let end = geometry.contentSize.height + inset.top + inset.bottom - geometry.containerSize.height
            return max(0, min(max(CardTitlePosition.handoff, end), geometry.contentOffset.y + inset.top))
        } action: { _, offset in
            updatePicker(at: offset)
        }
    }

    private func routeDetail(_ entry: PersonalRoute) -> some View {
        RouteDetailScreen(
            routeID: entry.routeId,
            climbingRepository: climbingRepository,
            initialRoute: entry.route,
            areaName: entry.areaName,
            climbingAreaID: entry.climbingAreaId,
            header: RouteCardHeader(origin: "library", closeCard: closeCard),
            personalRoutesStore: personalRoutesStore
        )
        .toolbar(.hidden, for: .navigationBar)
    }

    private var groupedRoutes: [LibraryRouteGroup] {
        guard case .loaded = personalRoutesStore.loadState else { return [] }
        let routes = personalRoutesStore.routes.filter { entry in
            switch selectedSection {
            case .saved: entry.isSaved
            case .ticked: entry.isTicked
            }
        }
        return LibraryRouteGroup.grouping(routes)
    }
}

// Keep the timer local to the initial load. Leaving the card or receiving
// a quick response cancels it before any placeholder rows are drawn.
private struct LibraryLoadingView: View {
    @State private var showsRows = false

    var body: some View {
        Color.clear
            .overlay(alignment: .top) {
                if showsRows { RouteListPlaceholder(label: "Loading your routes…") }
            }
            .task {
                do {
                    try await Task.sleep(for: .milliseconds(300))
                    showsRows = true
                } catch { return }
            }
    }
}
