import SwiftUI

struct DownloadedAreaRow: View {
    let area: ClimbingArea
    let isLastRow: Bool
    let store: OfflineDownloadsStore
    let open: () -> Void
    let remove: () -> Void

    private var ready: Bool { store.isAvailableOffline(areaID: area.id) }
    private var progress: Double { store.downloadProgress(for: area.id) ?? 0 }

    var body: some View {
        let operation = store.operation(for: area.id)
        HStack(spacing: KraxlerDesign.controlSpacing) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(area.name).font(.headline)
                    detail(for: operation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!ready || operation == .removing)
            .accessibilityIdentifier("open-download-\(area.id)")

            controls(for: operation)
                .frame(minWidth: KraxlerDesign.controlSize, minHeight: KraxlerDesign.controlSize)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("downloaded-area-\(area.id)")
    }

    @ViewBuilder
    private func detail(for operation: OfflineDownloadsStore.Operation) -> some View {
        switch operation {
        case .downloading, .paused:
            let label = operation == .paused ? "Paused" : "Downloading"
            Text("\(label) · \(progress.formatted(.percent.precision(.fractionLength(0))))")
                .monospacedDigit()
        case .failed(let reason):
            Text(reason).foregroundStyle(KraxlerDesign.downloadError)
        case .idle, .removing:
            if let manifest = store.manifest(for: area.id), ready {
                let count = manifest.routeCount
                let routes = count == 1 ? "1 route" : "\(count) routes"
                let date = manifest.refreshedAt.formatted(date: .abbreviated, time: .omitted)
                Text("\(routes) · Updated \(date)")
            } else {
                Text("Download incomplete")
            }
        }
    }

    @ViewBuilder
    private func controls(for operation: OfflineDownloadsStore.Operation) -> some View {
        switch operation {
        case .downloading:
            DownloadProgressButton(area: area, store: store)
                .accessibilityIdentifier("download-progress-\(area.id)")
        case .removing:
            ProgressView().accessibilityLabel("Removing \(area.name)")
        case .paused:
            actionButton("Resume", id: "resume")
        case .failed where store.hasTransfer(area.id):
            actionButton("Retry", id: "retry")
        case .idle, .failed:
            options
        }
    }

    private var options: some View {
        let update = UIAction(
            title: ready ? "Update" : "Complete download", image: UIImage(systemName: "arrow.clockwise")
        ) { _ in request() }
        let delete = UIAction(
            title: "Remove", image: UIImage(systemName: "trash"), attributes: .destructive
        ) { _ in remove() }
        return CardMenu(
            anchor: isLastRow ? .lastRow : .row, name: "Manage \(area.name)",
            identifier: "download-actions-\(area.id)", actions: [update, delete]
        ) {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: CardMenuAnchor.row.diameter, height: CardMenuAnchor.row.diameter)
                .glassEffect(.regular, in: .circle)
                .frame(width: KraxlerDesign.controlSize, height: KraxlerDesign.controlSize)
        }
    }

    private func actionButton(_ title: String, id: String) -> some View {
        Button(title, action: request)
            .buttonStyle(.borderless)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(KraxlerDesign.actionColor)
            .frame(minHeight: 44)
            .accessibilityIdentifier("download-\(id)-\(area.id)")
    }

    private func request() {
        // Keep cellular policy feedback in the area header, even on Retry.
        if store.mobileBlocked { open() }
        Task { await store.download(area) }
    }
}
