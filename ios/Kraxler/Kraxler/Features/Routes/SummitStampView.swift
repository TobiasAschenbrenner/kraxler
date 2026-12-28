import SwiftUI

struct SummitStamp: Identifiable {
    let id = UUID()
    let route: ClimbingRoute
    let area: String?
    let illustration: String
    let date: Date

    init(route: ClimbingRoute, area: String?, illustration: String, tickedAt: String?) {
        self.route = route
        self.area = area
        self.illustration = illustration
        date = tickedAt.flatMap { try? Date($0, strategy: .iso8601) } ?? .now
    }

    var details: String {
        [area, route.grade.value, route.lengthMeters.map { "\($0.formatted()) m" }]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

// Let the route own the tick and Undo action, but display the celebration
// above the entire map without a full-screen cover's vertical transition.
struct SummitStampPreference: PreferenceKey {
    static var defaultValue: SummitStampView? { nil }

    static func reduce(value: inout SummitStampView?, nextValue: () -> SummitStampView?) {
        value = nextValue() ?? value
    }
}

struct SummitStampView: View {
    let stamp: SummitStamp
    let undo: () async throws -> Void
    let done: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entered = false
    @State private var stamped = false
    @State private var undoing = false
    @State private var undoFailed = false

    private var revealed: Bool { entered || reduceMotion }

    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(spacing: 36) {
                    ticket
                        .rotationEffect(.degrees(reduceMotion ? 0 : -2.5))
                        .scaleEffect(revealed ? 1 : 0.96)
                    controls
                }
                .opacity(revealed ? 1 : 0)
                .frame(maxWidth: 324)
                .padding(.horizontal, 28)
                .padding(.vertical, 40)
                .frame(maxWidth: .infinity, minHeight: bounds.size.height)
                // Hit only the uncovered space. The ticket and its buttons
                // stay in front, and scrolling still belongs to the ScrollView.
                .background {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(perform: dismiss)
                        .accessibilityHidden(true)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(.black.opacity(0.45))
                .ignoresSafeArea()
                .opacity(revealed ? 1 : 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { dismiss() }
        .sensoryFeedback(.success, trigger: stamped)
        .task {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                entered = true
            }
            if !reduceMotion {
                try? await Task.sleep(for: .milliseconds(330))
            }
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.28)) {
                stamped = true
            }
        }
    }

    private var ticket: some View {
        VStack(spacing: 0) {
            Image("KraxlerMark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 38, height: 18)
                .foregroundStyle(SummitArtwork.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            SummitArtwork(illustration: stamp.illustration, stamped: stamped, reduceMotion: reduceMotion)

            Text(stamp.route.name)
                .font(.title.bold())
                .padding(.top, 11)
            Text(stamp.details)
                .font(.body.weight(.medium))
                .foregroundStyle(Color(red: 0.27, green: 0.34, blue: 0.39))
                .padding(.top, 5)
            perforation.padding(.vertical, 19)
            footer
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 18)
        .padding(.top, 20)
        .padding(.bottom, 18)
        .foregroundStyle(Color(red: 0.04, green: 0.19, blue: 0.28))
        .background {
            Image("TerrainContours")
                .resizable()
                .scaledToFill()
                .foregroundStyle(.black.opacity(0.08))
                .mask(LinearGradient(
                    stops: [.init(color: .black, location: 0.29), .init(color: .clear, location: 0.72)],
                    startPoint: .top, endPoint: .bottom
                ))
        }
        .background(Color(red: 0.985, green: 0.965, blue: 0.91))
        .clipShape(.rect(cornerRadius: 23))
        .contentShape(.rect(cornerRadius: 23))
        .compositingGroup()
        .shadow(color: .black.opacity(0.24), radius: 14, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Route ticked. \(stamp.route.name), \(stamp.details)")
        .accessibilityIdentifier("summit-stamp")
    }

    private var perforation: some View {
        GeometryReader { bounds in
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: bounds.size.width, y: 0))
            }
            .stroke(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            .opacity(0.3)
        }
        .frame(height: 1)
        .overlay {
            // Punch both edges at the divider, even if the footer wraps.
            HStack {
                Circle().frame(width: 16)
                Spacer()
                Circle().frame(width: 16)
            }
            .frame(height: 16)
            .padding(.horizontal, -26)
            .blendMode(.destinationOut)
        }
    }

    private var footer: some View {
        let date = Text(stamp.date.formatted(date: .abbreviated, time: .omitted))
        let discipline = Text(stamp.route.discipline.displayName)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                date.fixedSize()
                Spacer(minLength: 0)
                discipline.fixedSize()
            }
            VStack(spacing: 4) {
                date
                discipline
            }
        }
        .font(.system(.caption, design: .monospaced, weight: .semibold))
        .textCase(.uppercase)
    }

    private var controls: some View {
        VStack(spacing: KraxlerDesign.sectionSpacing) {
            if undoFailed {
                Text("Couldn’t undo the tick. Try again.")
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("undo-tick-error")
            }
            // Keep each glass surface independent so the blue fill stays
            // behind the Done label when the ticket appears.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: KraxlerDesign.controlSpacing))
                : AnyLayout(HStackLayout(spacing: KraxlerDesign.controlSpacing))
            layout {
                Button {
                    Task { await undoSelection() }
                } label: {
                    Text(undoing ? "Undoing…" : "Undo tick")
                        .cardActionLabel()
                        .foregroundStyle(.white)
                        .glassEffect(.regular.tint(.black.opacity(0.26)).interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
                .environment(\.colorScheme, .dark)
                .accessibilityIdentifier("undo-tick")
                Button("Done", action: dismiss)
                    .buttonStyle(CardPrimaryActionStyle())
                    .accessibilityIdentifier("stamp-done")
            }
            .disabled(undoing)
            .padding(.horizontal, 6)
        }
    }

    private func dismiss() {
        guard !undoing else { return }
        done()
    }

    private func undoSelection() async {
        guard !undoing else { return }
        undoing = true
        undoFailed = false
        defer { undoing = false }
        do { try await undo() } catch { undoFailed = true }
    }
}
