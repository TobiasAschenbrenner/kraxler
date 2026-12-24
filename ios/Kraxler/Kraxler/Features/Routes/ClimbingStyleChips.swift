import SwiftUI

struct ClimbingStyleChips: View {
    @Environment(\.cardSections) private var sections
    @Binding var selection: Set<ClimbingRoute.Style>

    var body: some View {
        ChipLayout {
            ForEach(ClimbingRoute.Style.allCases, id: \.self) { style in
                let selected = selection.contains(style)
                Button {
                    if selected { selection.remove(style) } else { selection.insert(style) }
                } label: {
                    // Reserve the heavier label’s width so selection never reflows a row.
                    Text(style.displayName)
                        .font(.body.weight(.semibold))
                        .hidden()
                        .overlay {
                            Text(style.displayName)
                                .font(.body.weight(selected ? .semibold : .medium))
                                .foregroundStyle(selected ? KraxlerDesign.selectedChipLabel : .primary)
                        }
                        .padding(.horizontal, 18)
                        .frame(minHeight: 46)
                        .background(
                            selected ? KraxlerDesign.selectedChipFill : sections.control,
                            in: Capsule()
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(style.displayName)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("style-" + style.rawValue)
            }
        }
    }
}

// Wrap at the available width, including at larger text sizes.
private struct ChipLayout: Layout {
    private let gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layout(width: bounds.width, subviews: subviews)
        for (view, frame) in zip(subviews, result.frames) {
            view.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func layout(width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var cursor = CGPoint.zero
        var size = CGSize.zero
        for view in subviews {
            let item = view.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if cursor.x > 0 && cursor.x + item.width > width {
                cursor = CGPoint(x: 0, y: size.height + gap)
            }
            let frame = CGRect(origin: cursor, size: item)
            frames.append(frame)
            size.width = max(size.width, frame.maxX)
            size.height = max(size.height, frame.maxY)
            cursor.x = frame.maxX + gap
        }
        return (size, frames)
    }
}
