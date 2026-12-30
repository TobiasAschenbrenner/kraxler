import SwiftUI
import UIKit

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
        FilterRow(title: "Grade System") {
            Picker("Grade System", selection: $filters.gradeSystem) {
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
        let placeholder = emptyLabel ?? (isMinimum ? "Min" : "Max")
        return Group {
            if values.count >= 40 {
                DeferredRangeMenu(
                    values: values, selection: selection, placeholder: placeholder, label: label
                )
            } else {
                Picker(name, selection: selection) {
                    Text(placeholder).tag(nil as Value?)
                    ForEach(values, id: \.self) { Text(label($0)).tag($0) }
                }
            }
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

// Length and pitch ranges alone have 300 options. Only build the native
// menu for the endpoint being opened, using the current selection.
private struct DeferredRangeMenu<Value: Hashable>: UIViewRepresentable {
    let values: [Value]
    @Binding var selection: Value?
    let placeholder: String
    let label: (Value) -> String

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .system)
        button.showsMenuAsPrimaryAction = true
        button.preferredMenuElementOrder = .fixed
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        let title = selection.map(label) ?? placeholder
        var style = UIButton.Configuration.plain()
        style.title = title
        style.image = UIImage(systemName: "chevron.up.chevron.down")
        style.preferredSymbolConfigurationForImage = .init(textStyle: .caption1, scale: .medium)
        style.imagePlacement = .trailing
        style.imagePadding = 5
        style.contentInsets = .zero
        style.baseForegroundColor = UIColor(KraxlerDesign.actionColor)
        button.configuration = style
        button.accessibilityValue = title
        button.isEnabled = context.environment.isEnabled
        button.menu = UIMenu(children: [
            UIDeferredMenuElement.uncached { complete in
                func action(_ value: Value?) -> UIAction {
                    UIAction(title: value.map(label) ?? placeholder,
                             state: selection == value ? .on : .off) { _ in
                        selection = value
                    }
                }
                complete([action(nil)] + values.map { action($0) })
            }
        ])
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIButton, context: Context) -> CGSize? {
        let size = uiView.intrinsicContentSize
        return CGSize(width: max(44, size.width), height: max(44, size.height))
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
