import SwiftUI

struct MapLoadStatusView: View {
    let status: MapScreenModel.LoadStatus
    let onRetry: () -> Void

    var body: some View {
        switch status {
        case .idle, .loaded:
            EmptyView()

        case .loading:
            statusPill {
                ProgressView()
                Text("Loading areas")
            }

        case .failed(let message):
            statusPill {
                Text(message)
                Button("Try again", action: onRetry)
                    .fontWeight(.semibold)
                    .frame(minHeight: 44)
            }
        }
    }

    private func statusPill<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 8) {
            content()
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 13)
        .frame(minHeight: 38)
        .kraxlerGlassSurface(cornerRadius: 19)
        .padding(.top, 156)
    }
}
