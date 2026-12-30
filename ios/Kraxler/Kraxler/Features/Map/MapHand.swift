import SwiftUI

enum MapHand: String, CaseIterable, Identifiable {
    case left, right
    static let storageKey = "mapHand"
    var id: String { rawValue }
    var alignment: Alignment { self == .left ? .bottomLeading : .bottomTrailing }
}

struct MapHandSection: View {
    @AppStorage(MapHand.storageKey) private var hand = MapHand.right

    var body: some View {
        Section("Map Controls") {
            Picker("Map Controls", selection: $hand) {
                ForEach(MapHand.allCases) { choice in
                    Text(choice.rawValue.capitalized).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Map Controls")
            .accessibilityIdentifier("preferred-hand")
            .padding(.vertical, 8)
        }
        .listRowBackground(CardSectionFill(\.group))
    }
}
