import SwiftUI

struct RouteFilterSheet: View {
    let preview: RouteFilterPreview
    let retry: () async -> Void
    let onBack: () -> Void
    let onApply: (RouteFilters) -> Void

    @State private var draft: RouteFilters
    @State private var retries = 0
    @State private var leaving = false
    private let hadFilters: Bool

    init(
        filters: RouteFilters,
        preview: RouteFilterPreview,
        retry: @escaping () async -> Void,
        onBack: @escaping () -> Void,
        onApply: @escaping (RouteFilters) -> Void
    ) {
        hadFilters = !filters.isEmpty
        self.preview = preview
        self.retry = retry
        self.onBack = onBack
        self.onApply = onApply
        _draft = State(initialValue: filters)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KraxlerDesign.sectionGroupSpacing) {
                CardSection(title: "Climb") {
                    rows { ClimbFilterRows(filters: $draft) }
                }
                CardSection(title: "Climbing style") {
                    ClimbingStyleChips(selection: $draft.styles)
                }
                CardSection(title: "Route") {
                    rows { RouteFilterRows(filters: $draft) }
                }
            }
            .padding(.horizontal, KraxlerDesign.pagePadding)
            .padding(.vertical, KraxlerDesign.cardContentGap)
        }
        .cardScrolling()
        .scrollingCardHeader {
            CardFormHeader(title: "Map & area filters") {
                Button("Clear") { draft = RouteFilters() }
                    .accessibilityIdentifier("filters-clear")
                    .disabled(draft.isEmpty)
            }
        }
        .contentMargins(.bottom, KraxlerDesign.cardActionClearance + KraxlerDesign.sectionSpacing, for: .scrollContent)
        .fadeBehindCardActions(fullWidth: true)
        .preference(key: CardActionPreference.self, value: .filters(FilterApplyButton(
            preview: preview, draft: $draft, hadFilters: hadFilters, leaving: $leaving,
            retry: { retries += 1 }, apply: {
                onApply(draft)
                back()
            }
        )))
        .cardBackNavigation(action: back)
        .containerBackground(.clear, for: .navigation)
        .toolbar(.hidden, for: .navigationBar)
        .tint(KraxlerDesign.actionColor)
        .task(id: retries) {
            if retries > 0 { await retry() }
        }
    }

    private func rows(@ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, KraxlerDesign.sectionSpacing)
            .background {
                CardSectionFill(\.control).clipShape(.rect(cornerRadius: KraxlerDesign.cardRadius))
            }
    }

    private func back() {
        leaving = true
        onBack()
    }
}

struct FilterApplyButton: View {
    let preview: RouteFilterPreview
    @Binding var draft: RouteFilters
    let hadFilters: Bool
    @Binding var leaving: Bool
    let retry: () -> Void
    let apply: () -> Void

    @State private var completed: (request: FilterCountRequest, result: FilterResult)?

    var body: some View {
        if !leaving {
            let request = FilterCountRequest(preview: preview, filters: draft)
            button(for: request)
                .task(id: request) {
                    let result = await request.count()
                    guard !Task.isCancelled else { return }
                    completed = (request, result)
                }
        }
    }

    private func button(for request: FilterCountRequest) -> some View {
        // Keep the label steady while a new count arrives. A previous count
        // must never allow applying a different selection or viewport.
        let result = completed?.result ?? .loading
        // Clearing must still work when the current viewport is empty or offline.
        let canClear = draft.isEmpty && hadFilters && !result.hasMatches && result != .loading
        let enabled = result.hasMatches || canClear || result == .unavailable
        return Button {
            guard completed?.request == request else { return }
            if result == .unavailable && !canClear {
                retry()
            } else {
                apply()
            }
        } label: {
            Text(canClear ? "Clear filters" : result.title)
        }
        .buttonStyle(CardPrimaryActionStyle())
        .disabled(!enabled)
        .accessibilityIdentifier("filters-apply")
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.vertical, KraxlerDesign.controlSpacing)
    }
}
