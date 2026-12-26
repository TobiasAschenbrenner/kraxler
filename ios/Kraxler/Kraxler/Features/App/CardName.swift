import SwiftUI

/// A single readable pass for a name that cannot fit between the card controls.
struct CardName: View {
    let name: String
    var showsBrandMark = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ViewThatFits(in: .horizontal) {
            label.fixedSize(horizontal: true, vertical: false)
            if reduceMotion {
                label.truncationMode(.tail)
            } else {
                OverflowingName(name: name, label: label).id(name)
            }
        }
        .lineLimit(1)
    }

    @ViewBuilder private var label: some View {
        if showsBrandMark {
            HStack(spacing: 7) {
                KraxlerBrandMark(size: 24)
                Text(name)
            }
        } else {
            Text(name)
        }
    }
}

private struct OverflowingName<Label: View>: View {
    let name: String
    let label: Label
    @Environment(\.layoutDirection) private var direction
    @State private var labelWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    @State private var fadeLeading = false

    private let gap: CGFloat = 36
    private let speed: CGFloat = 29

    var body: some View {
        // Only the original label takes up space and is read by VoiceOver.
        Text(name)
            .foregroundStyle(.clear)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .leading) {
                HStack(spacing: gap) {
                    label
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { labelWidth = $0 }
                    label
                }
                .fixedSize()
                .offset(x: direction == .rightToLeft ? offset : -offset)
                .allowsHitTesting(false)
            }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [fadeLeading ? .clear : .black, .black],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: 16)
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 28)
                }
            }
            .contentShape(.accessibility, Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(name))
            .accessibilityAddTraits(.isStaticText)
            .task(id: labelWidth) {
                offset = 0
                fadeLeading = false
                guard labelWidth > 0 else { return }
                let distance = labelWidth + gap
                let duration = Double(distance / speed)
                do {
                    try await Task.sleep(for: .seconds(1.35))
                    withAnimation(.linear(duration: duration)) { offset = distance }
                    withAnimation(.easeIn(duration: 0.3)) { fadeLeading = true }
                    try await Task.sleep(for: .seconds(max(0, duration - 0.4)))
                    withAnimation(.easeOut(duration: 0.4)) { fadeLeading = false }
                } catch { return }
            }
    }
}
