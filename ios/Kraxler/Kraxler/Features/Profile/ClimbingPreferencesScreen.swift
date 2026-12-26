import SwiftUI

struct ClimbingPreferencesScreen: View {
    let store: ProfileStore
    let apiClient: APIClient
    @State private var draft: ClimbingPreferences
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    init(store: ProfileStore, apiClient: APIClient) {
        self.store = store
        self.apiClient = apiClient
        _draft = State(initialValue: store.preferences)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KraxlerDesign.sectionGroupSpacing) {
                ClimbingPreferenceFields(draft: $draft) {
                    CardSectionHeading(title: "What do you climb?")
                }
                if saveFailed { Text("Couldn’t save preferences.").foregroundStyle(.red) }
            }
            .padding(.horizontal, KraxlerDesign.pagePadding)
            .padding(.top, KraxlerDesign.cardContentGap)
            .padding(.bottom)
        }
        .cardScrolling()
        .scrollingCardHeader {
            CardFormHeader(title: "Climbing preferences") {
                Button("Save", action: save)
                    .accessibilityIdentifier("preferences-save")
            }
        }
        .cardBackNavigation()
        .containerBackground(.clear, for: .navigation)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func save() {
        do {
            try store.save(draft)
            Task { await store.syncPreferences(using: apiClient) }
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

struct ClimbingPreferenceFields<Heading: View>: View {
    typealias Discipline = ClimbingRoute.Discipline
    @Binding var draft: ClimbingPreferences
    @ViewBuilder let heading: Heading
    @State private var expanded: Discipline?
    @Environment(\.cardSections) private var sections

    var body: some View {
        VStack(alignment: .leading, spacing: KraxlerDesign.sectionGroupSpacing) {
            VStack(alignment: .leading, spacing: KraxlerDesign.sectionHeadingGap) {
                heading
                HStack(spacing: 8) {
                    ForEach(ClimbingPreferences.order, id: \.self) { style in
                        styleTile(style)
                    }
                }
            }
            if !draft.choices.isEmpty {
                CardSection(title: "Preferred grades") {
                    ForEach(ClimbingPreferences.order, id: \.self) { style in
                        if let range = draft.choices[style] {
                            gradeSection(style, range: range)
                        }
                    }
                }
            }
        }
    }

    private func styleTile(_ style: Discipline) -> some View {
        let selected = draft.choices[style] != nil
        return Button {
            draft.toggle(style)
            expanded = selected ? nil : style
        } label: {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Image(style.icon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 26, height: 26)
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16))
                            .transition(.identity)
                    }
                }
                Text(style.shortName).font(.subheadline.bold()).minimumScaleFactor(0.7).lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(selected ? KraxlerDesign.selectedTileLabel : Color.primary)
            .background(selected ? KraxlerDesign.selectedTileFill : sections.control,
                        in: .rect(cornerRadius: KraxlerDesign.compactRadius))
        }
        .buttonStyle(PreferenceTileStyle())
        .stablePreferenceLabel()
        .accessibilityLabel(style.shortName)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("preference-\(style.rawValue)")
    }

    private func gradeSection(_ style: Discipline, range: ClimbingPreferences.GradeRange) -> some View {
        let binding = Binding(get: { draft.choices[style] ?? range }, set: { draft.set($0, for: style) })
        return VStack(spacing: KraxlerDesign.sectionHeadingGap) {
            Button {
                expanded = expanded == style ? nil : style
            } label: {
                HStack {
                    Text(style.shortName).font(.headline)
                    Spacer()
                    Text(range.summary).foregroundStyle(.secondary)
                    Image(systemName: expanded == style ? "chevron.up" : "chevron.down")
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                // Keep the title, summary and chevron together while the
                // previous editor closes and this row takes its place.
                .geometryGroup()
                .stablePreferenceLabel()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("preference-grades-\(style.rawValue)")
            .accessibilityValue(expanded == style ? "Expanded" : "Collapsed")
            if expanded == style {
                Picker("Grade system", selection: binding.scale) {
                    ForEach(style.scales, id: \.self) { scale in
                        Text(scale == .fontainebleau ? "Font" : scale.displayName).tag(scale)
                    }
                }
                .pickerStyle(.segmented)
                FilterRangeRow(title: "Grade", values: range.scale.values,
                               minimum: binding.minimum, maximum: binding.maximum,
                               emptyLabel: "Any") { $0 }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(sections.control, in: .rect(cornerRadius: KraxlerDesign.cardRadius))
    }
}

private extension View {
    func stablePreferenceLabel() -> some View {
        transaction {
            $0.animation = nil
            $0.disablesAnimations = true
        }
    }
}

private struct PreferenceTileStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}
