import SwiftUI

// A quick response cancels the delay before loading rows can flash mid-slide.
struct DelayedPlaceholder<Content: View>: View {
    var enabled = true
    @ViewBuilder let content: () -> Content
    @State private var ready = false

    var body: some View {
        Color.clear
            .overlay(alignment: .top) {
                if ready || !enabled { content() }
            }
            .task {
                guard enabled else { return }
                do {
                    try await Task.sleep(for: .milliseconds(300))
                    ready = true
                } catch { return }
            }
    }
}

struct RouteListPlaceholder: View {
    @Environment(\.cardSections) private var sections
    let label: LocalizedStringKey

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { index in
                if index > 0 { Divider() }
                HStack(spacing: KraxlerDesign.controlSpacing) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(index.isMultiple(of: 2) ? "Route name here" : "Route name")
                            .font(.headline)
                        Text("Discipline · Length")
                            .font(.caption)
                    }
                    Spacer()
                    Circle().opacity(0.25).frame(width: 20, height: 20)
                }
                .padding(.vertical, KraxlerDesign.sectionSpacing)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, KraxlerDesign.sectionSpacing)
        .background(sections.group, in: .rect(cornerRadius: KraxlerDesign.cardRadius))
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .modifier(LoadingPlaceholder(label: label))
    }
}

struct RouteDetailPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: KraxlerDesign.controlSpacing) {
                Text("Route name").font(KraxlerDesign.cardTitle)
                Text("Grade · Discipline").font(.subheadline)
                RoundedRectangle(cornerRadius: KraxlerDesign.cardRadius).opacity(0.22).frame(height: 88)
            }
            .padding(.horizontal, KraxlerDesign.pagePadding)
        }
        .modifier(LoadingPlaceholder(label: "Loading route…"))
    }
}

private struct LoadingPlaceholder: ViewModifier {
    let label: LocalizedStringKey
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .foregroundStyle(.secondary)
            .redacted(reason: .placeholder)
            .phaseAnimator(reduceMotion ? [1.0] : [1.0, 0.65]) { view, opacity in
                // Pulse the tint without animating the initial list layout.
                view.transaction { $0.animation = nil }.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: 0.9)
            }
            .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
    }
}

#Preview("Loading routes") {
    RouteListPlaceholder(label: "Loading routes…")
}
