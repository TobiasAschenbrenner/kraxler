// xcode: set sdk=iOS

//
//  ContentView.swift
//  Kraxler
//
//  Created by Tobias Aschenbrenner on 29.10.26.
//

import SwiftData
import SwiftUI

struct ContentView: View {
    private let apiClient: APIClient
    @State private var climbingRepository: ClimbingRepository
    @State private var personalRoutesStore: PersonalRoutesStore
    @State private var offlineDownloadsStore: OfflineDownloadsStore
    @Environment(AuthSession.self) private var authSession

    init(
        apiClient: APIClient = APIClient(),
        modelContainer: ModelContainer,
        connectivity: ConnectivityMonitor? = nil,
        offlineTopoStore: OfflineTopoStore? = nil,
        offlineMapStore: OfflineMapStore
    ) {
        self.apiClient = apiClient
        let offlineStore = OfflineClimbingStore(modelContainer: modelContainer)
        let repository = ClimbingRepository(
            apiClient: apiClient,
            offlineStore: offlineStore,
            connectivity: connectivity,
            topoStore: offlineTopoStore
        )
        _climbingRepository = State(initialValue: repository)
        _offlineDownloadsStore = State(
            initialValue: OfflineDownloadsStore(
                climbingRepository: repository,
                offlineMapStore: offlineMapStore
            )
        )
        _personalRoutesStore = State(
            initialValue: PersonalRoutesStore(
                apiClient: apiClient, cache: LibraryCache(container: modelContainer), connectivity: connectivity
            )
        )
    }

    var body: some View {
        authenticatedContent
            .onChange(of: authSession.account?.id, initial: true) { _, accountID in
                personalRoutesStore.selectAccount(accountID)
            }
    }

    @ViewBuilder
    private var authenticatedContent: some View {
        switch authSession.configurationState {
        case .loading:
            ZStack {
                KraxlerScreenBackground(showsTopography: true)

                VStack(spacing: 18) {
                    HStack(spacing: 10) {
                        Text("Kraxler")
                            .font(.largeTitle.bold())
                        KraxlerBrandMark(size: 44)
                    }
                    ProgressView()
                }
            }
            .accessibilityIdentifier("authentication-loading")

        case .ready where authSession.isAuthenticated:
            MapScreen(
                personalRoutesStore: personalRoutesStore,
                climbingRepository: climbingRepository,
                offlineDownloadsStore: offlineDownloadsStore,
                apiClient: apiClient
            )
            .id(authSession.account?.id)

        case .notConfigured, .ready:
            NavigationStack {
                AuthenticationScreen()
            }
        }
    }
}
