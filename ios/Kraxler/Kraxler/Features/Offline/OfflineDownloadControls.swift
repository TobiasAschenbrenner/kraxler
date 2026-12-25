import SwiftUI

struct OfflineDownloadControl: View {
    let area: ClimbingArea
    let store: OfflineDownloadsStore

    var body: some View {
        switch store.operation(for: area.id) {
        case .downloading:
            let progress = store.downloadProgress(for: area.id) ?? 0
            ProgressView(value: progress, total: 1)
                .progressViewStyle(DownloadRing())
                .areaActionTarget()
                .accessibilityLabel("Downloading area")
                .accessibilityValue(progress.formatted(.percent.precision(.fractionLength(0))))
                .accessibilityIdentifier("offline-download-progress")
        case .paused:
            Button("Resume") { Task { await store.download(area) } }
        case .removing:
            ProgressView()
                .progressViewStyle(.circular)
                .areaActionTarget()
                .accessibilityLabel("Removing downloaded area")
                .accessibilityIdentifier("offline-download-progress")
        case .idle, .failed:
            if store.hasAnyDownload(areaID: area.id) {
                downloadMenu
            } else {
                Button {
                    Task { await store.download(area) }
                } label: {
                    Image(systemName: "icloud.and.arrow.down")
                        .foregroundStyle(KraxlerDesign.actionColor)
                        .areaActionTarget()
                }
                .accessibilityLabel("Download area")
                .accessibilityIdentifier("offline-download-button")
            }
        }
    }

    private var downloadMenu: some View {
        let ready = store.isAvailableOffline(areaID: area.id)
        return Menu {
            Button(ready ? "Update download" : "Complete download", systemImage: "arrow.clockwise") {
                Task { await store.download(area) }
            }
            Button("Remove download", systemImage: "trash", role: .destructive) {
                Task { await store.remove(areaID: area.id) }
            }
        } label: {
            Image(systemName: ready ? "checkmark.icloud" : "exclamationmark.icloud")
                .foregroundStyle(ready ? KraxlerDesign.actionColor : KraxlerDesign.warning)
                .areaActionTarget()
        }
        .accessibilityLabel("Offline options")
        .accessibilityValue(ready ? "Available offline" : "Download incomplete")
        .accessibilityIdentifier("offline-download-menu")
    }
}

struct DownloadRing: ProgressViewStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let fraction = configuration.fractionCompleted ?? 0
        ZStack {
            Circle().stroke(.secondary.opacity(0.25), lineWidth: 3)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(KraxlerDesign.actionColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .linear(duration: 0.18), value: fraction)
            Image(systemName: "arrow.down").font(.caption.bold())
        }
        .frame(width: 30, height: 30)
    }
}

struct OfflineDownloadWarning: View {
    let areaID: String
    let store: OfflineDownloadsStore

    var body: some View {
        switch store.operation(for: areaID) {
        case .failed(let message):
            warning(message, id: "offline-download-error")
        case .idle where store.hasIncompleteDownload(areaID: areaID):
            warning("Download incomplete", id: "offline-download-incomplete")
        default:
            EmptyView()
        }
    }

    private func warning(_ text: String, id: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(KraxlerDesign.warning)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, KraxlerDesign.pagePadding)
            .padding(.bottom, 8)
            .accessibilityIdentifier(id)
    }
}
