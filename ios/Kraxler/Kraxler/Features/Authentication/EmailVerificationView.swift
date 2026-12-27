import SwiftUI

struct RegistrationVerificationScreen: View {
    @Environment(AuthSession.self) private var session
    @State private var signOutFailed = false

    var body: some View {
        ZStack {
            KraxlerScreenBackground(showsTopography: true)
            ScrollView {
                VStack(spacing: 40) {
                    HStack(spacing: 12) {
                        Text("Kraxler").font(.system(.largeTitle, design: .rounded, weight: .bold))
                        KraxlerBrandMark(size: 44)
                    }
                    EmailVerificationView(address: session.registration?.email ?? "") {
                        await session.sendVerification()
                    }
                    Button("Back to sign in") {
                        do { try session.signOut() } catch { signOutFailed = true }
                    }
                    .buttonStyle(KraxlerLinkButtonStyle())
                    .accessibilityIdentifier("verification-sign-out")
                    if signOutFailed { Text("Couldn’t sign out. Try again.").foregroundStyle(KraxlerDesign.warning) }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 72)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

struct EmailVerificationView: View {
    let address: String
    let resend: () async -> Void
    @Environment(AuthSession.self) private var session

    var body: some View {
        CheckEmailView(address: address, sentAt: session.verification.sentAt,
                       sending: session.sendingLink, errorMessage: session.verificationError?.localizedDescription,
                       isPasswordReset: false, resend: resend)
    }
}

struct CheckEmailView: View {
    let address: String
    let sentAt: Date?
    let sending: Bool
    let errorMessage: String?
    let isPasswordReset: Bool
    let resend: () async -> Void

    var body: some View {
        VStack(spacing: 14) {
            if !isPasswordReset {
                Image(systemName: "envelope")
                    .font(.title)
                    .foregroundStyle(KraxlerDesign.accent)
                    .frame(width: 64, height: 64)
                    .glassEffect(in: .circle)
                    .accessibilityHidden(true)
            }
            Text("Check your email")
                .font(isPasswordReset ? .largeTitle.bold() : .title2.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("verification-title")
            VStack(spacing: 4) {
                if isPasswordReset {
                    Text("We’ve sent a reset link to")
                        .foregroundStyle(.secondary)
                } else if sentAt != nil {
                    Text("Open the link we sent to").foregroundStyle(.secondary)
                } else if !sending {
                    Text("Verify your address to continue.").foregroundStyle(.secondary)
                }
                Text(address).font(.body.weight(.medium)).textSelection(.enabled)
            }
            if let errorMessage {
                Text(errorMessage).font(.subheadline).foregroundStyle(KraxlerDesign.warning)
                    .accessibilityIdentifier("verification-error")
            }
            if sending {
                ProgressView().frame(minHeight: KraxlerDesign.controlSize)
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let seconds = EmailVerificationState(sentAt: sentAt).remaining(at: context.date)
                    let label = seconds > 0 ? String(format: "Resend in 0:%02d", seconds) : "Resend link"
                    Button(label) { Task { await resend() } }
                        .buttonStyle(KraxlerPillButtonStyle())
                        .monospacedDigit()
                        .disabled(seconds > 0)
                        .accessibilityIdentifier("verification-resend")
                }
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}
