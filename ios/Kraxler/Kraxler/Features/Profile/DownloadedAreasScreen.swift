import SwiftUI

struct DownloadedAreasScreen: View {
    let offlineDownloadsStore: OfflineDownloadsStore

    var body: some View {
        let downloads = offlineDownloadsStore.downloadedManifests
        Group {
            if downloads.isEmpty {
                ContentUnavailableView(
                    "No downloads",
                    systemImage: "icloud.and.arrow.down",
                    description: nil
                )
            } else {
                List(downloads) { manifest in
                    DownloadedAreaRow(manifest: manifest, store: offlineDownloadsStore)
                }
                .cardScrolling()
                .listStyle(.plain)
                .contentMargins(.top, 0, for: .scrollContent)
                .scrollContentBackground(.hidden)
            }
        }
        .containerBackground(.clear, for: .navigation)
        .tint(KraxlerDesign.accent)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            CardHeader {
                CardBackButton()
                    .accessibilityIdentifier("downloads-back")
                Spacer()
            }
            .overlay {
                Text("Downloads")
                    .font(KraxlerDesign.navigationTitle)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("downloaded-areas-screen")
            }
            .padding(.top, KraxlerDesign.grabberHeight)
            .padding(.bottom, KraxlerDesign.controlSpacing)
        }
        .task {
            await offlineDownloadsStore.load()
        }
    }
}
