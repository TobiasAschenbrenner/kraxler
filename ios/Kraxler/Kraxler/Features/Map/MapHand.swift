import SwiftUI

enum MapHand: String, CaseIterable, Identifiable {
    case left, right
    static let storageKey = "mapHand"
    var id: String { rawValue }
    var alignment: Alignment { self == .left ? .bottomLeading : .bottomTrailing }
}

struct MapHandSection: View {
    @Environment(\.cardSections) private var sections
    @AppStorage(MapHand.storageKey) private var hand = MapHand.right

    var body: some View {
        Section("Map controls") {
            VStack(alignment: .leading, spacing: KraxlerDesign.controlSpacing) {
                KraxlerSettingsLabel(title: "Preferred hand", systemImage: "hand.raised")
                Picker("Preferred hand", selection: $hand) {
                    ForEach(MapHand.allCases) { choice in
                        Text(choice.rawValue.capitalized).tag(choice)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("preferred-hand")
            }
            .padding(.vertical, 8)
        }
        .listRowBackground(sections.group)
    }
}
