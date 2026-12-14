import SwiftUI

struct AppliedRouteFilters: View {
    @Binding var filters: RouteFilters

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(filters.activeTags, id: \.self) { tag in
                    let title = filters.title(for: tag)
                    Button {
                        filters.remove(tag)
                    } label: {
                        HStack(spacing: 6) {
                            Text(title)
                            Image(systemName: "xmark")
                                .font(.caption.bold())
                                .foregroundStyle(KraxlerDesign.actionColor)
                        }
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 38)
                        .background(KraxlerDesign.accent.opacity(0.13), in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(title) filter")
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

struct MapFilterSummary: View {
    @Binding var filters: RouteFilters

    var body: some View {
        let tags = filters.activeTags
        if let first = tags.first {
            Button {
                filters = RouteFilters()
            } label: {
                HStack(spacing: 6) {
                    Text(filters.title(for: first)).lineLimit(1)
                    if tags.count > 1 { Text("+\(tags.count - 1)") }
                    Image(systemName: "xmark").font(.caption.bold())
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 13)
                .frame(minHeight: 38)
                .glassEffect(.regular.interactive(), in: .capsule)
                .frame(minHeight: 44)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clear map and area filters")
            .accessibilityValue(tags.map { filters.title(for: $0) }.joined(separator: ", "))
            .accessibilityIdentifier("map-clear-filters")
        }
    }
}
