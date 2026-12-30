import SwiftUI

/// A single readable pass for a name that cannot fit between the card controls.
struct CardName: View {
    let name: String
    var showsBrandMark = false
    var alignmentProgress: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ViewThatFits(in: .horizontal) {
            label.fixedSize(horizontal: true, vertical: false)
            if reduceMotion {
                label.truncationMode(.tail)
            } else {
                OverflowingName(name: name, label: label, alignmentProgress: alignmentProgress).id(name)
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
    let alignmentProgress: CGFloat
    @Environment(\.layoutDirection) private var direction
    @State private var labelWidth: CGFloat = 0
    @State private var scrollStart: Date?
    @State private var heldOffset: CGFloat = 0

    private let gap: CGFloat = 36
    private let speed: CGFloat = 29
    private var distance: CGFloat { labelWidth + gap }

    private func offset(at time: Date) -> CGFloat {
        guard let scrollStart else { return heldOffset }
        return min(distance, max(0, time.timeIntervalSince(scrollStart) * speed))
    }

    var body: some View {
        TimelineView(.animation(paused: scrollStart == nil)) { tick in
            let position = offset(at: tick.date)
            let nearestStart = position > distance / 2 ? distance : 0
            let visible = position + (nearestStart - position) * alignmentProgress
            scrollingLabel(offset: visible)
        }
        .task(id: alignmentProgress > 0 ? 0 : labelWidth) {
            heldOffset = offset(at: Date())
            scrollStart = nil
            guard alignmentProgress == 0, labelWidth > 0, heldOffset < distance else { return }
            do {
                if heldOffset == 0 { try await Task.sleep(for: .seconds(1.35)) }
                scrollStart = Date().addingTimeInterval(-heldOffset / speed)
                try await Task.sleep(for: .seconds((distance - heldOffset) / speed))
                heldOffset = distance
                scrollStart = nil
            } catch { return }
        }
    }

    private func scrollingLabel(offset: CGFloat) -> some View {
        let edgeOpacity = 1 - min(1, offset / (speed * 0.3), (distance - offset) / (speed * 0.4))
        // Only the original label takes up space and is read by VoiceOver.
        return Text(name)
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
                    LinearGradient(colors: [.black.opacity(edgeOpacity), .black],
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
    }
}
