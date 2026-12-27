import SwiftUI
import UIKit

struct AuthenticationScreen: View {
    enum Mode: String, Hashable {
        case signIn = "Sign In"
        case createAccount = "Create Account"
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(AuthSession.self) private var authSession
    @State private var errorMessage: String?
    @State private var isSigningInWithApple = false
    @State private var isSigningInWithGoogle = false

    var body: some View {
        ZStack {
            KraxlerScreenBackground(showsTopography: true)

            if authSession.configurationState == .notConfigured {
                ContentUnavailableView {
                    Label("Account setup pending", systemImage: "person.crop.circle.badge.exclamationmark")
                } description: {
                    Text("Firebase still needs to be connected before accounts can be used.")
                }
            } else {
                landingContent
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("authentication-screen")
    }

    private var landingContent: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: 116)

                brand

                deletionFeedback
                    .frame(maxWidth: .infinity, minHeight: 88)

                signInActions
                    .disabled(authSession.deleting)
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 28)
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationDestination(for: Mode.self) { mode in
            CredentialsScreen(mode: mode)
        }
    }

    @ViewBuilder
    private var deletionFeedback: some View {
        if authSession.deleting {
            ProgressView()
                .accessibilityLabel("Deleting account")
                .accessibilityIdentifier("deletion-progress")
        } else if let notice = authSession.deletionNotice {
            HStack(spacing: 8) {
                Image(systemName: notice == .deleted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(notice == .deleted ? KraxlerDesign.actionColor : KraxlerDesign.warning)
                    .accessibilityHidden(true)
                Text(notice.message)
                    .accessibilityIdentifier(notice == .deleted ? "deletion-success" : "deletion-unconfirmed")
            }
            .font(.subheadline.weight(.medium))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .kraxlerGlassSurface(cornerRadius: 22)
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                AccessibilityNotification.Announcement(notice.message).post()
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
                withAnimation(.easeOut(duration: 0.2)) { authSession.dismissDeletionNotice() }
            }
            .onDisappear { authSession.dismissDeletionNotice() }
        } else {
            Color.clear.frame(height: 1)
        }
    }

    private var signInActions: some View {
        VStack(spacing: 12) {
            NavigationLink(value: Mode.createAccount) {
                Text("Create Account")
            }
            .buttonStyle(KraxlerPrimaryButtonStyle(prominent: true))
            .accessibilityIdentifier("authentication-create-account")

            NavigationLink(value: Mode.signIn) {
                Text("Sign In")
            }
            .buttonStyle(KraxlerPrimaryButtonStyle())
            .accessibilityIdentifier("authentication-sign-in")

            divider
                .padding(.vertical, 12)

            SocialAuthenticationButton(
                title: "Continue with Apple",
                systemImage: "apple.logo",
                isLoading: isSigningInWithApple,
                isDisabled: isSigningInWithApple || isSigningInWithGoogle
            ) {
                Task { await signInWithApple() }
            }
            .accessibilityIdentifier("authentication-apple")

            SocialAuthenticationButton(
                title: "Continue with Google",
                systemImage: "g.circle.fill",
                assetName: "GoogleMark",
                isLoading: isSigningInWithGoogle,
                isDisabled: isSigningInWithApple || isSigningInWithGoogle
            ) {
                Task { await signInWithGoogle() }
            }
            .accessibilityIdentifier("authentication-google")

            if authSession.needsSignIn {
                Text("Please sign in again. If you confirmed a new email, use it here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.subheadline)
                    .foregroundStyle(KraxlerDesign.warning)
                    .accessibilityIdentifier("authentication-social-error")
            }
            if authSession.disconnectHelp == .deletedNeedsAppleDisconnect {
                Text("To disconnect Apple, go to Settings → your name → Sign in with Apple → Kraxler → Delete.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("apple-disconnect-help")
            } else if authSession.disconnectHelp == .deletedNeedsGoogleDisconnect {
                Link("Disconnect Kraxler in your Google Account", destination: URL(string: "https://myaccount.google.com/connections")!)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("google-disconnect-help")
            }
        }
    }

    private var brand: some View {
        HStack(alignment: .center, spacing: 14) {
            Text("Kraxler")
                .font(.system(size: 48, weight: .bold, design: .rounded))

            KraxlerBrandMark(size: 58)
        }
        .accessibilityElement(children: .combine)
    }

    private var divider: some View {
        HStack(spacing: 16) {
            Rectangle()
                .fill(.secondary.opacity(0.42))
                .frame(height: 0.5)

            Text("or")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            Rectangle()
                .fill(.secondary.opacity(0.42))
                .frame(height: 0.5)
        }
    }

    private func signInWithApple() async {
        guard let presentationAnchor = UIApplication.shared.kraxlerKeyWindow else {
            errorMessage = "Couldn’t open Apple sign-in."
            return
        }

        isSigningInWithApple = true
        errorMessage = nil
        defer { isSigningInWithApple = false }

        do {
            try await authSession.signInWithApple(presentationAnchor: presentationAnchor)
        } catch AuthenticationClientError.cancelled {
            return
        } catch {
            errorMessage = "Couldn’t sign in with Apple."
        }
    }

    private func signInWithGoogle() async {
        guard let presentingViewController = UIApplication.shared.kraxlerTopViewController else {
            errorMessage = "Couldn’t open Google sign-in."
            return
        }

        isSigningInWithGoogle = true
        errorMessage = nil
        defer { isSigningInWithGoogle = false }

        do {
            try await authSession.signInWithGoogle(
                presentingViewController: presentingViewController
            )
        } catch AuthenticationClientError.cancelled {
            return
        } catch {
            errorMessage = "Couldn’t sign in with Google."
        }
    }
}

extension View {
    /// Keep Back in the same moving view as the form during navigation.
    func authenticationNavigation() -> some View {
        safeAreaInset(edge: .top, alignment: .leading, spacing: 0) {
            CardBackButton()
                .padding(.leading, KraxlerDesign.pagePadding)
        }
        .cardBackNavigation()
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct SocialAuthenticationButton: View {
    let title: String
    let systemImage: String
    var assetName: String? = nil
    let isLoading: Bool
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isLoading {
                    ProgressView()
                } else {
                    if let assetName {
                        Image(assetName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                    } else {
                        Image(systemName: systemImage)
                            .font(.system(size: 22))
                    }
                }

                Text(title)
            }
        }
        .buttonStyle(KraxlerPrimaryButtonStyle())
        .disabled(isDisabled)
    }
}

extension UIApplication {
    var kraxlerKeyWindow: UIWindow? {
        connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }

    var kraxlerTopViewController: UIViewController? {
        let rootViewController = kraxlerKeyWindow?.rootViewController

        return topViewController(from: rootViewController)
    }

    private func topViewController(from viewController: UIViewController?) -> UIViewController? {
        if let navigationController = viewController as? UINavigationController {
            return topViewController(from: navigationController.visibleViewController)
        }

        if let tabBarController = viewController as? UITabBarController {
            return topViewController(from: tabBarController.selectedViewController)
        }

        if let presentedViewController = viewController?.presentedViewController {
            return topViewController(from: presentedViewController)
        }

        return viewController
    }
}

#Preview {
    NavigationStack {
        AuthenticationScreen()
    }
    .environment(AuthSession())
}
