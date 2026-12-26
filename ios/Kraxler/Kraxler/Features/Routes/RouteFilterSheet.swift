import SwiftUI

struct RouteFilterSheet: View {
    let preview: RouteFilterPreview
    let retry: () async -> Void
    let onBack: () -> Void
    let onApply: (RouteFilters) -> Void

    @Environment(\.cardSections) private var sections
    @State private var draft: RouteFilters
    @State private var retries = 0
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
            VStack(alignment: .leading, spacing: 22) {
                section("Climb") {
                    rows { ClimbFilterRows(filters: $draft) }
                }
                section("Climbing style") {
                    ClimbingStyleChips(selection: $draft.styles)
                }
                section("Route") {
                    rows { RouteFilterRows(filters: $draft) }
                }
            }
            .padding(.horizontal, KraxlerDesign.pagePadding)
            .padding(.vertical, 8)
        }
        .cardScrolling()
        .scrollingCardHeader {
            CardFormHeader(title: "Map & area filters") {
                Button("Clear") { draft = RouteFilters() }
                    .accessibilityIdentifier("filters-clear")
                    .disabled(draft.isEmpty)
            }
        }
        .safeAreaBar(edge: .bottom, spacing: 0) { applyButton }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .cardBackNavigation(action: onBack)
        .containerBackground(.clear, for: .navigation)
        .toolbar(.hidden, for: .navigationBar)
        .tint(KraxlerDesign.actionColor)
        .task(id: retries) {
            if retries > 0 { await retry() }
        }
    }

    private func section(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .textCase(.uppercase)
                .tracking(0.9)
                .foregroundStyle(KraxlerDesign.actionColor)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rows(@ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, KraxlerDesign.sectionSpacing)
            .background(sections.control, in: .rect(cornerRadius: KraxlerDesign.cardRadius))
    }

    private var applyButton: some View {
        let result = preview.result(for: draft)
        // Clearing must still work when the current viewport is empty or offline.
        let canClear = draft.isEmpty && hadFilters && !result.hasMatches && result != .loading
        let enabled = result.hasMatches || canClear || result == .unavailable
        return Button {
            if result == .unavailable && !canClear {
                retries += 1
            } else {
                onApply(draft)
                onBack()
            }
        } label: {
            Text(canClear ? "Clear filters" : result.title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(Capsule())
        }
        .buttonStyle(FilterActionStyle())
        .disabled(!enabled)
        .accessibilityIdentifier("filters-apply")
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.vertical, KraxlerDesign.controlSpacing)
    }
}

private struct FilterActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        if isEnabled {
            configuration.label
                .foregroundStyle(KraxlerDesign.filterLabel)
                .glassEffect(.regular.tint(KraxlerDesign.filterFill.opacity(0.84)).interactive(), in: .capsule)
        } else {
            // A disabled glass surface lets chip labels show through in half mode.
            configuration.label
                .foregroundStyle(KraxlerDesign.inactiveFilterLabel)
                .background(KraxlerDesign.inactiveFilterFill, in: .capsule)
        }
    }
}
