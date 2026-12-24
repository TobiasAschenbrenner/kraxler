import SwiftUI

struct ClimbFilterRows: View {
    @Binding var filters: RouteFilters

    var body: some View {
        FilterRow(title: "Discipline") {
            Picker("Discipline", selection: $filters.discipline) {
                Text("Any").tag(nil as ClimbingRoute.Discipline?)
                ForEach(ClimbingRoute.Discipline.allCases, id: \.self) {
                    Text($0.displayName).tag($0)
                }
            }
        }
        Divider()
        FilterRow(title: "Grade system") {
            Picker("Grade system", selection: $filters.gradeSystem) {
                Text("Any").tag(nil as ClimbingRoute.GradeSystem?)
                ForEach(ClimbingRoute.GradeSystem.allCases, id: \.self) {
                    Text($0.displayName).tag($0)
                }
            }
            .accessibilityIdentifier("filter-grade-system")
            .onChange(of: filters.gradeSystem) {
                filters.gradeMin = nil
                filters.gradeMax = nil
            }
        }
        Divider()
        FilterRangeRow(
            title: "Grade", values: filters.gradeSystem?.values ?? [],
            minimum: $filters.gradeMin, maximum: $filters.gradeMax
        ) { $0 }
    }
}

struct RouteFilterRows: View {
    @Binding var filters: RouteFilters

    var body: some View {
        FilterRangeRow(
            title: "Length", values: Array(1...100),
            minimum: $filters.lengthMin, maximum: $filters.lengthMax
        ) { "\($0) m" }
        Divider()
        FilterRangeRow(
            title: "Pitches", values: Array(1...50),
            minimum: $filters.pitchesMin, maximum: $filters.pitchesMax
        ) { String($0) }
    }
}

struct FilterRangeRow<Value: Hashable>: View {
    let title: String
    let values: [Value]
    @Binding var minimum: Value?
    @Binding var maximum: Value?
    var emptyLabel: String? = nil
    let label: (Value) -> String

    var body: some View {
        FilterRow(title: title) {
            HStack(spacing: 6) {
                picker(isMinimum: true, selection: $minimum)
                Text("–").foregroundStyle(.secondary).accessibilityHidden(true)
                picker(isMinimum: false, selection: $maximum)
            }
            .disabled(values.isEmpty)
        }
    }

    private func picker(isMinimum: Bool, selection: Binding<Value?>) -> some View {
        let name = (isMinimum ? "Minimum " : "Maximum ") + title.lowercased()
        return Picker(name, selection: selection) {
            Text(emptyLabel ?? (isMinimum ? "Min" : "Max")).tag(nil as Value?)
            ForEach(values, id: \.self) { Text(label($0)).tag($0) }
        }
        .accessibilityLabel(name)
        .accessibilityIdentifier("filter-" + title.lowercased() + (isMinimum ? "-min" : "-max"))
        .onChange(of: selection.wrappedValue) {
            // Compare grade positions on the selected scale, never alphabetically.
            guard let minimum, let maximum,
                  let low = values.firstIndex(of: minimum),
                  let high = values.firstIndex(of: maximum), low > high else { return }
            if isMinimum { self.maximum = minimum } else { self.minimum = maximum }
        }
    }
}

private struct FilterRow<Control: View>: View {
    let title: String
    @ViewBuilder let control: Control

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(title).fixedSize()
                Spacer(minLength: 4)
                control.fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                control
            }
            .padding(.vertical, 8)
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, minHeight: 55, alignment: .leading)
        .font(.body.weight(.medium))
    }
}
