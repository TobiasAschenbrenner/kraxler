import SwiftUI

struct OfflineDownloadControl: View {
    let area: ClimbingArea
    let store: OfflineDownloadsStore

    var body: some View {
        switch store.operation(for: area.id) {
        case .downloading:
            DownloadProgressButton(area: area, store: store)
                .areaActionTarget()
                .accessibilityIdentifier("offline-download-progress")
        case .paused:
            Button {
                Task { await store.download(area) }
            } label: {
                Image(systemName: "play.circle")
                    .foregroundStyle(KraxlerDesign.actionColor)
                    .areaActionTarget()
            }
            .accessibilityLabel("Resume download")
            .accessibilityIdentifier("offline-download-resume")
        case .removing:
            ProgressView()
                .progressViewStyle(.circular)
                .areaActionTarget()
                .accessibilityLabel("Removing downloaded area")
                .accessibilityIdentifier("offline-download-progress")
        case .idle, .failed:
            if store.hasAnyDownload(areaID: area.id) && !store.hasTransfer(area.id) {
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

struct DownloadProgressButton: View {
    let area: ClimbingArea
    let store: OfflineDownloadsStore

    var body: some View {
        let progress = store.downloadProgress(for: area.id) ?? 0
        Button {
            store.pause(area.id)
        } label: {
            ProgressView(value: progress, total: 1)
                .progressViewStyle(DownloadRing())
                .foregroundStyle(KraxlerDesign.actionColor)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pause download")
        .accessibilityValue(progress.formatted(.percent.precision(.fractionLength(0))))
    }
}
