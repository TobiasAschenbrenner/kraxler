import SwiftUI

struct RouteFilterSheet: View {
    let preview: RouteFilterPreview
    let retry: () async -> Void
    let onApply: (RouteFilters) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: RouteFilters
    @State private var retries = 0
    private let hadFilters: Bool

    init(
        filters: RouteFilters,
        preview: RouteFilterPreview,
        retry: @escaping () async -> Void,
        onApply: @escaping (RouteFilters) -> Void
    ) {
        hadFilters = !filters.isEmpty
        self.preview = preview
        self.retry = retry
        self.onApply = onApply
        _draft = State(initialValue: filters)
    }

    var body: some View {
        VStack(spacing: 0) {
            CardFormHeader(title: "Map & area filters") {
                Button("Clear") { draft = RouteFilters() }
                    .accessibilityIdentifier("filters-clear")
                    .disabled(draft.isEmpty)
            }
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
            Divider()
            applyButton
        }
        .background(KraxlerDesign.cardBackground)
        .tint(KraxlerDesign.actionColor)
        .presentationBackground(KraxlerDesign.cardBackground)
        .presentationDragIndicator(.visible)
        .presentationDetents([.large])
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
            .background(KraxlerDesign.sectionBackground, in: .rect(cornerRadius: KraxlerDesign.cardRadius))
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
                dismiss()
            }
        } label: {
            Text(canClear ? "Clear filters" : result.title)
                .font(.headline)
                .foregroundStyle(enabled ? KraxlerDesign.cardBackground : .secondary)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(enabled ? Color.primary : KraxlerDesign.sectionBackground, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier("filters-apply")
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.vertical, KraxlerDesign.controlSpacing)
    }
}
