import SwiftUI

struct ForgotPasswordScreen: View {
    @Binding var email: String
    @Environment(AuthSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var sentAt: Date?
    @State private var sending = false
    @State private var failure: CredentialFailure?
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            KraxlerScreenBackground(showsTopography: true)
            ScrollView {
                VStack(spacing: sentAt == nil ? 8 : 28) {
                    if let sentAt {
                        KraxlerBrandMark(size: 56)
                        CheckEmailView(address: email, sentAt: sentAt, sending: sending,
                                       errorMessage: failure?.localizedDescription, isPasswordReset: true,
                                       resend: requestLink)
                        Button("Back to Sign In") { dismiss() }
                            .buttonStyle(KraxlerLinkButtonStyle())
                            .accessibilityIdentifier("reset-back")
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Reset Password")
                                .font(.largeTitle.bold())
                                .accessibilityAddTraits(.isHeader)
                            Text("Enter your email to get a reset link.")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 20)

                        authenticationField(systemImage: "envelope") {
                            TextField("Email", text: $email)
                                .textContentType(.emailAddress)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .focused($focused)
                                .submitLabel(.send)
                                .onSubmit { Task { await requestLink() } }
                                .disabled(sending)
                                .accessibilityIdentifier("reset-email")
                        }
                        .dismissKeyboardOnOutsideTap(when: focused)
                        CredentialWarning(failure: failure)
                        Button {
                            Task { await requestLink() }
                        } label: {
                            if sending { ProgressView() } else { Text("Send Reset Link") }
                        }
                        .buttonStyle(KraxlerPrimaryButtonStyle(prominent: true))
                        .disabled(sending || email.isEmpty)
                        .accessibilityIdentifier("reset-send")
                    }
                }
                .frame(maxWidth: 520)
                .padding(.horizontal, 24)
                .padding(.top, sentAt == nil ? 58 : 36)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .authenticationNavigation()
        .onChange(of: email) { failure = nil }
    }

    private func requestLink() async {
        guard !sending, !email.isEmpty,
              EmailVerificationState(sentAt: sentAt).remaining(at: Date()) == 0 else { return }
        sending = true
        failure = nil
        focused = false
        defer { sending = false }
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await session.requestPasswordReset(email: address)
            email = address
            sentAt = Date()
        } catch {
            failure = CredentialFailure(error)
        }
    }
}
