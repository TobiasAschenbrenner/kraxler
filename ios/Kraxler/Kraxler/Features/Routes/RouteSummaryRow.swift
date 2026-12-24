import SwiftUI

struct RouteSummaryRow: View {
    let route: ClimbingRoute
    var personalState: PersonalRouteState?
    var missingDownload = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(route.name)
                        .font(.headline)
                        .lineLimit(2)

                    Text(route.grade.value)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(KraxlerDesign.accent)
                }

                Text(detailText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            if personalState?.isSaved == true {
                Image(systemName: "bookmark.fill")
                    .foregroundStyle(KraxlerDesign.actionColor)
                    .accessibilityLabel("Saved")
            }
            if personalState?.isTicked == true {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(KraxlerDesign.actionColor)
                    .accessibilityLabel("Ticked")
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private var detailText: String {
        var details = [route.discipline.displayName]
        if let lengthMeters = route.lengthMeters {
            details.append("\(lengthMeters.formatted()) m")
        }
        if let pitches = route.pitches, pitches > 1 {
            details.append("\(pitches) pitches")
        }
        if missingDownload { details.append("Not downloaded") }
        return details.joined(separator: " · ")
    }
}
