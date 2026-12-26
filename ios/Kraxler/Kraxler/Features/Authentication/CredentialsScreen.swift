import SwiftUI

struct CredentialsScreen: View {
    let mode: AuthenticationScreen.Mode

    @Environment(AuthSession.self) private var authSession
    @State private var email = ""
    @State private var password = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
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
                    VStack(alignment: .leading, spacing: 24) {
                        if mode == .createAccount {
                            KraxlerBrandMark(size: 62)
                        }
                        Text(mode.rawValue)
                            .font(.largeTitle.bold())
                            .accessibilityIdentifier("authentication-form-title")
                    }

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
                            }
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(isPasswordVisible ? "Hide password" : "Show password")
                            .frame(minWidth: 28, minHeight: 44)
                        }
                        .textContentType(mode == .signIn ? .password : .newPassword)
                        .accessibilityIdentifier("authentication-password")
                    }

                    if mode == .createAccount {
                        Label("Use at least \(AccountPasswordPolicy.minimumLength) characters", systemImage: "checkmark.shield")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("authentication-error")
                    }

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
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func authenticationField<FieldContent: View>(
        systemImage: String,
        @ViewBuilder content: () -> FieldContent
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 22)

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

    private var canSubmit: Bool {
        email.contains("@") && (mode == .createAccount
            ? AccountPasswordPolicy.accepts(password)
            : !password.isEmpty)
    }

    private func submit() async {
        isSubmitting = true
        errorMessage = nil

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
            errorMessage = error.localizedDescription
        }
    }
}
