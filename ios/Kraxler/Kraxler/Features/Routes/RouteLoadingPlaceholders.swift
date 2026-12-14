import SwiftUI

struct RouteListPlaceholder: View {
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
        .padding(.horizontal, KraxlerDesign.sectionSpacing)
        .background(.primary.opacity(0.05), in: .rect(cornerRadius: KraxlerDesign.cardRadius))
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .modifier(LoadingPlaceholder(label: label))
    }
}

struct RouteDetailPlaceholder: View {
    @Environment(\.isMapCardExpanded) private var expanded

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if expanded {
                Rectangle().opacity(0.22).frame(height: 206)
            } else {
                Color.clear.frame(height: KraxlerDesign.grabberHeight + KraxlerDesign.controlSize)
            }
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
                view.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: 0.9)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
    }
}

#Preview("Loading routes") {
    RouteListPlaceholder(label: "Loading routes…")
}
