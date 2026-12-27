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
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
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
                offlineMapStore: offlineMapStore,
                defaults: modelContainer.configurations.first?.isStoredInMemoryOnly == true ? nil : .standard
            )
        )
        _personalRoutesStore = State(
            initialValue: PersonalRoutesStore(
                apiClient: apiClient, cache: LibraryCache(container: modelContainer), connectivity: connectivity
            )
        )
    }

    private struct LibrarySession: Equatable {
        let accountID: String?
        let networkRevision: Int
    }

    private struct EmailCheck: Equatable {
        let id: String?
        let pending: Bool
        let online: Bool
        let active: Bool
    }

    var body: some View {
        let showingDeletion = authSession.showDeletion && authSession.account != nil && authSession.pendingRemoval == nil
        let accountID = authSession.pendingRemoval == nil ? authSession.account?.id : nil
        let check = EmailCheck(
            id: authSession.registration?.id ?? accountID,
            pending: authSession.registration != nil ||
                (authSession.confirmingChange && authSession.verification.replacement != nil),
            online: !climbingRepository.isOffline, active: scenePhase == .active
        )
        ZStack {
            authenticatedContent
                .allowsHitTesting(!showingDeletion)
                .accessibilityHidden(showingDeletion)
                .environment(\.mapBackdropBlur, showingDeletion ? 2 : 0)

            if showingDeletion, let account = authSession.account {
                Color(red: 0.06, green: 0.1, blue: 0.17)
                    .opacity(colorScheme == .dark ? 0.38 : 0.21)
                    .ignoresSafeArea()
                    .onTapGesture { authSession.cancelDeletionConfirmation() }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                AccountDeletionDialog(offlineCount: offlineDownloadsStore.downloadedAreaCount) { removeDownloads in
                    await deleteAccount(account, removeDownloads: removeDownloads)
                }
                .id(account.id)
                .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.94)))
            }
        }
        .animation(.easeOut(duration: 0.18), value: showingDeletion)
        .task(id: check) {
            guard check.id != nil, check.online, check.active else { return }
            // Refresh on return to the app. Poll only while a confirmation is on screen.
            await authSession.refreshIdentity()
            var delay = 3
            while check.pending && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                await authSession.refreshIdentity()
                delay = min(delay + 1, 15)
            }
        }
        .onChange(of: accountID, initial: true) { _, id in
            personalRoutesStore.selectAccount(id)
        }
        .task(id: LibrarySession(accountID: accountID, networkRevision: climbingRepository.networkRevision)) {
            guard !Task.isCancelled, let accountID, accountID == authSession.account?.id else { return }
            personalRoutesStore.selectAccount(accountID)
            guard !climbingRepository.isOffline else { return }
            await personalRoutesStore.syncPending()
            guard !Task.isCancelled else { return }
            await personalRoutesStore.load(force: true)
        }
        .onChange(of: climbingRepository.networkRevision) {
            offlineDownloadsStore.networkChanged()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await personalRoutesStore.syncPending() } }
        }
    }

    private func deleteAccount(_ account: AuthenticatedAccount, removeDownloads: Bool) async {
        let client = apiClient.forAccount(account.id)
        do {
            try await authSession.deleteAccount(
                account, removeDownloads: removeDownloads,
                eraseData: { _ in try await client.eraseAccountData(serverDeletesIdentity: account.provider != .apple) },
                eraseServerIdentity: { _ in try await client.eraseServerIdentity() },
                eraseLibrary: { try personalRoutesStore.eraseLibrary(for: $0) },
                eraseDownloads: { try await offlineDownloadsStore.removeAllForAccountDeletion() }
            )
        } catch {
            authSession.reportDeletionError(error, for: account.id)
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

        case .ready where authSession.registration != nil:
            RegistrationVerificationScreen()

        case .ready where authSession.isAuthenticated && authSession.pendingRemoval == nil:
            if let account = authSession.account {
                let client = apiClient.forAccount(account.id)
                OnboardingFlow(account: account, apiClient: client) { profile in
                    MapScreen(
                        profile: profile,
                        personalRoutesStore: personalRoutesStore,
                        climbingRepository: climbingRepository,
                        offlineDownloadsStore: offlineDownloadsStore,
                        apiClient: client
                    )
                }
                .id(account.id)
            }

        case .notConfigured, .ready:
            NavigationStack {
                AuthenticationScreen {
                    guard let account = authSession.account, let remove = authSession.pendingRemoval else { return }
                    await deleteAccount(account, removeDownloads: remove)
                }
            }
        }
    }
}
