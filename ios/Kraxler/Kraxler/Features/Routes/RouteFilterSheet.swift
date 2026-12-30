import SwiftUI

struct RouteFilterSheet: View {
    @Binding var filters: RouteFilters
    let preview: RouteFilterPreview
    let retry: () async -> Void
    var isMapFilter = false
    let onBack: () -> Void

    @State private var retries = 0
    @State private var leaving = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KraxlerDesign.sectionGroupSpacing) {
                CardSection(title: "Climb") {
                    rows { ClimbFilterRows(filters: $filters) }
                }
                CardSection(title: "Climbing Style") {
                    ClimbingStyleChips(selection: $filters.styles)
                }
                CardSection(title: "Route") {
                    rows { RouteFilterRows(filters: $filters) }
                }
            }
            .padding(.horizontal, KraxlerDesign.pagePadding)
            .padding(.vertical, KraxlerDesign.cardContentGap)
        }
        .cardScrolling()
        .scrollingCardHeader {
            CardFormHeader(title: "Map & Area Filters") {
                Button("Clear") { filters = RouteFilters() }
                    .accessibilityIdentifier("filters-clear")
                    .disabled(filters.isEmpty)
            }
        }
        .contentMargins(.bottom, KraxlerDesign.cardActionClearance + KraxlerDesign.sectionSpacing, for: .scrollContent)
        // This form has a full-width fixed button. Only it needs a bottom fade.
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: KraxlerDesign.controlSize)
                Color.clear.frame(height: KraxlerDesign.cardActionClearance)
            }
        }
        .preference(key: CardActionPreference.self, value: .filters(FilterApplyButton(
            preview: preview, filters: filters, leaving: $leaving,
            retry: { retries += 1 }, close: back
        )))
        .cardBackNavigation(local: isMapFilter, leaving: $leaving, action: back)
        .cardPageBackground()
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
    let filters: RouteFilters
    @Binding var leaving: Bool
    let retry: () -> Void
    let close: () -> Void

    @State private var completed: (request: FilterCountRequest, result: FilterResult)?

    var body: some View {
        if !leaving {
            let request = FilterCountRequest(preview: preview, filters: filters)
            button(for: request)
                .task(id: request) {
                    let result = await request.count()
                    guard !Task.isCancelled else { return }
                    completed = (request, result)
                }
        }
    }

    private func button(for request: FilterCountRequest) -> some View {
        let result: FilterResult = if case .unavailable = preview {
            .unavailable
        } else if let completed, completed.request == request {
            completed.result
        } else {
            .loading
        }
        return Button(result.title, action: result == .unavailable ? retry : close)
            .buttonStyle(CardPrimaryActionStyle())
            .accessibilityIdentifier("filters-apply")
            .padding(.horizontal, KraxlerDesign.pagePadding)
            .padding(.vertical, KraxlerDesign.controlSpacing)
    }
}
