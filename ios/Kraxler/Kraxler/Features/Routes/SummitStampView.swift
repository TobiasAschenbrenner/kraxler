import SwiftUI

struct SummitStamp: Identifiable {
    let id = UUID()
    let route: ClimbingRoute
    let area: String?
    let localTopo: URL?
    let date: Date

    init(route: ClimbingRoute, area: String?, localTopo: URL?, tickedAt: String?) {
        self.route = route
        self.area = area
        self.localTopo = localTopo
        date = tickedAt.flatMap { try? Date($0, strategy: .iso8601) } ?? .now
    }

    var details: String {
        [area, route.grade.value, route.lengthMeters.map { "\($0.formatted()) m" }]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

struct SummitStampView: View {
    let stamp: SummitStamp
    let undo: () async throws -> Void
    let done: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entered = false
    @State private var stamped = false
    @State private var undoing = false
    @State private var undoFailed = false

    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(spacing: 36) {
                    ticket
                        .rotationEffect(.degrees(reduceMotion ? 0 : (entered ? -4 : 5)))
                        .scaleEffect(entered || reduceMotion ? 1 : 0.8)
                        .offset(y: entered || reduceMotion ? 0 : 90)
                        .opacity(entered || reduceMotion ? 1 : 0)
                    controls
                }
                .frame(maxWidth: 324)
                .padding(.horizontal, 28)
                .padding(.vertical, 40)
                .frame(maxWidth: .infinity, minHeight: bounds.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(.black.opacity(0.45))
        .background(.ultraThinMaterial)
        .accessibilityAction(.escape) { if !undoing { done() } }
        .sensoryFeedback(.success, trigger: stamped)
        .task {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.18)) {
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
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                KraxlerBrandMark(size: 46)
                Spacer()
                Text("CLIMB LOG").font(.subheadline.bold()).tracking(1.7)
            }
            .padding(.bottom, 16)

            SummitArtwork(stamp: stamp)
                .frame(height: 190)
                .clipShape(.rect(cornerRadius: 12))
                .overlay(alignment: .bottomTrailing) {
                    seal
                        .rotationEffect(.degrees(reduceMotion ? 0 : 18))
                        .scaleEffect(stamped || reduceMotion ? 1 : 1.8)
                        .opacity(stamped || reduceMotion ? 1 : 0)
                        .offset(x: 3, y: 22)
                }
            Text(stamp.route.name)
                .font(.title.bold())
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 30)
            Text(stamp.details)
                .font(.body.weight(.medium))
                .padding(.top, 5)
            Rectangle()
                .stroke(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .frame(height: 1)
                .opacity(0.3)
                .padding(.vertical, 17)
            HStack {
                Text(stamp.date.formatted(date: .abbreviated, time: .omitted))
                Spacer(minLength: 6)
                Text(stamp.route.discipline.displayName)
            }
            .font(.system(.caption, design: .monospaced, weight: .semibold))
            .textCase(.uppercase)
        }
        .padding(18)
        .foregroundStyle(Color(red: 0.04, green: 0.19, blue: 0.28))
        .background(Color(red: 0.985, green: 0.98, blue: 0.95), in: .rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.26), radius: 22, y: 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Route ticked. \(stamp.route.name), \(stamp.details)")
        .accessibilityIdentifier("summit-stamp")
    }

    private var seal: some View {
        VStack(spacing: 2) {
            Image(systemName: "mountain.2.fill").font(.system(size: 26))
            Text("SENT").font(.system(size: 13, weight: .heavy)).tracking(1.5)
        }
        .foregroundStyle(Color(red: 0, green: 0.28, blue: 0.43))
        .frame(width: 80, height: 80)
        .overlay {
            Circle().strokeBorder(Color(red: 0, green: 0.28, blue: 0.43), lineWidth: 3)
        }
        .padding(4)
        .background(Color(red: 0.73, green: 0.93, blue: 1), in: Circle())
        .shadow(color: .black.opacity(0.22), radius: 4, y: 3)
    }

    private var controls: some View {
        VStack(spacing: KraxlerDesign.sectionSpacing) {
            if undoFailed {
                Text("Couldn’t undo the tick. Try again.")
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("undo-tick-error")
            }
            HStack(spacing: 14) {
                Button(undoing ? "Undoing…" : "Undo tick") {
                    Task { await undoSelection() }
                }
                .accessibilityIdentifier("undo-tick")
                .foregroundStyle(.white)
                .background(.black.opacity(0.48), in: Capsule())
                Button("Done", action: done)
                    .accessibilityIdentifier("stamp-done")
                    .foregroundStyle(.black)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(StampButtonStyle())
            .disabled(undoing)
        }
    }

    private func undoSelection() async {
        guard !undoing else { return }
        undoing = true
        undoFailed = false
        defer { undoing = false }
        do { try await undo() } catch { undoFailed = true }
    }
}

private struct StampButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .padding(.horizontal, 24)
            .frame(minHeight: 50)
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.65 : 1)
    }
}
