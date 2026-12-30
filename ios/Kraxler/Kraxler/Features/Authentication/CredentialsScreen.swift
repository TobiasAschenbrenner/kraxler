import SwiftUI

struct CredentialsScreen: View {
    @State private var mode: AuthenticationScreen.Mode

    init(mode: AuthenticationScreen.Mode) {
        _mode = State(initialValue: mode)
    }

    @Environment(AuthSession.self) private var authSession
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var email = ""
    @State private var password = ""
    @State private var isSubmitting = false
    @State private var failure: CredentialFailure?
    @State private var showingReset = false
    @State private var isPasswordVisible = false
    @FocusState private var focusedField: Field?

    private enum Field {
        case email
        case password
    }

    var body: some View {
        ZStack {
            KraxlerScreenBackground(showsTopography: true)

            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text(mode.rawValue)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("authentication-form-title")

                    VStack(spacing: 14) {
                        authenticationField(systemImage: "envelope") {
                            TextField("Email", text: $email)
                                .focused($focusedField, equals: .email)
                                .submitLabel(.next)
                                .onSubmit { focusedField = .password }
                        }
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .dismissKeyboardOnOutsideTap(when: focusedField == .email)
                        .accessibilityIdentifier("authentication-email")

                        authenticationField(systemImage: "lock") {
                            Group {
                                if isPasswordVisible {
                                    TextField("Password", text: $password)
                                } else {
                                    SecureField("Password", text: $password)
                                }
                            }
                                .focused($focusedField, equals: .password)
                                .submitLabel(.go)
                                .onSubmit {
                                    guard canSubmit, !isSubmitting else { return }
                                    Task { await submit() }
                                }
                            Button {
                                isPasswordVisible.toggle()
                            } label: {
                                Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .foregroundStyle(KraxlerDesign.actionColor)
                            .accessibilityLabel(isPasswordVisible ? "Hide password" : "Show password")
                            .padding(.trailing, -8)
                        }
                        .textContentType(mode == .signIn ? .password : .newPassword)
                        // Start a fresh AutoFill field when leaving password creation.
                        .id(mode)
                        .dismissKeyboardOnOutsideTap(when: focusedField == .password)
                        .accessibilityIdentifier("authentication-password")
                    }
                    .disabled(isSubmitting)

                    feedbackRow
                        .padding(.top, -24)

                    Button {
                        Task { await submit() }
                    } label: {
                        Group {
                            if isSubmitting {
                                ProgressView()
                            } else {
                                Text("Continue")
                            }
                        }
                        .frame(height: 22)
                    }
                    .buttonStyle(KraxlerPrimaryButtonStyle(prominent: true))
                    .disabled(!canSubmit || isSubmitting)
                    .accessibilityIdentifier("authentication-submit")
                }
                .frame(maxWidth: 520)
                .padding(.horizontal, 24)
                .padding(.top, 58)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            if mode == .signIn, email.isEmpty, let suggested = authSession.takeSignInSuggestion() {
                email = suggested
                focusedField = .password
            }
        }
        .onChange(of: email) { failure = nil }
        .onChange(of: password) { failure = nil }
        .navigationDestination(isPresented: $showingReset) {
            ForgotPasswordScreen(email: $email)
        }
        .authenticationNavigation()
    }

    private var feedbackRow: some View {
        // Choose the arrangement from the text size, never from the error state.
        let stacked = dynamicTypeSize >= .xxLarge
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))

        return layout {
            ZStack(alignment: .leading) {
                CredentialWarning(failure: failure)
                if mode == .createAccount {
                    Label("Use at least \(AccountPasswordPolicy.minimumLength) characters", systemImage: "checkmark.shield")
                        .foregroundStyle(.secondary)
                        .opacity(failure == nil ? 1 : 0)
                        .accessibilityHidden(failure != nil)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Group {
                if mode == .signIn {
                    Button("Forgot password?") {
                        password = ""
                        failure = nil
                        focusedField = nil
                        showingReset = true
                    }
                    .accessibilityIdentifier("authentication-forgot-password")
                } else {
                    Button("Sign In") {
                        password = ""
                        email = email.trimmingCharacters(in: .whitespacesAndNewlines)
                        isPasswordVisible = false
                        failure = nil
                        mode = .signIn
                        focusedField = .password
                    }
                    .opacity(failure == .inUse ? 1 : 0)
                    .disabled(failure != .inUse)
                    .accessibilityHidden(failure != .inUse)
                    .accessibilityIdentifier("authentication-existing-sign-in")
                }
            }
            .buttonStyle(KraxlerLinkButtonStyle())
            .fixedSize(horizontal: !stacked, vertical: true)
            .disabled(isSubmitting)
        }
        .font(.subheadline.weight(.medium))
    }

    private var canSubmit: Bool {
        email.contains("@") && (mode == .createAccount
            ? AccountPasswordPolicy.accepts(password)
            : !password.isEmpty)
    }

    private func submit() async {
        guard canSubmit, !isSubmitting else { return }
        guard EmailVerificationState.isValidAddress(email.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            failure = .invalidEmail
            return
        }
        isSubmitting = true
        failure = nil

        defer { isSubmitting = false }

        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            switch mode {
            case .signIn:
                try await authSession.signIn(email: email, password: password)
            case .createAccount:
                try await authSession.createAccount(email: email, password: password)
            }
        } catch {
            failure = CredentialFailure(error)
        }
    }
}

struct CredentialWarning: View {
    let failure: CredentialFailure?

    var body: some View {
        // Reserve the tallest message at the available width, including wrapped lines.
        ZStack(alignment: .leading) {
            ForEach(CredentialFailure.allCases, id: \.self) { message in
                Label(message.localizedDescription, systemImage: "exclamationmark.triangle.fill")
                    .opacity(failure == message ? 1 : 0)
                    .accessibilityHidden(failure != message)
                    .accessibilityIdentifier("authentication-error")
            }
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(KraxlerDesign.warning)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
    }
}

extension View {
    func authenticationField<FieldContent: View>(
        systemImage: String? = nil,
        @ViewBuilder content: () -> FieldContent
    ) -> some View {
        HStack(spacing: 12) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
            }

            content()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 56)
        .background(
            Color(.secondarySystemBackground).opacity(0.94),
            in: RoundedRectangle(cornerRadius: KraxlerDesign.compactRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: KraxlerDesign.compactRadius)
                .stroke(.primary.opacity(0.08), lineWidth: 0.5)
        }
    }
}
