// xcode: set sdk=iOS

//
//  KraxlerApp.swift
//  Kraxler
//
//  Created by Tobias Aschenbrenner on 29.10.26.
//

import GoogleSignIn
import SwiftData
import SwiftUI

@main
struct KraxlerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    @State private var services = AppServices.forLaunch()

    var body: some Scene {
        WindowGroup {
            ContentView(
                apiClient: services.apiClient,
                modelContainer: services.modelContainer,
                connectivity: services.connectivity,
                offlineTopoStore: services.offlineTopoStore,
                offlineMapStore: services.offlineMapStore
            )
            .environment(services.authSession)
            .modelContainer(services.modelContainer)
            .preferredColorScheme(appearance.colorScheme)
            .onOpenURL { url in
                GIDSignIn.sharedInstance.handle(url)
            }
            .task { await services.start() }
        }
    }
}
