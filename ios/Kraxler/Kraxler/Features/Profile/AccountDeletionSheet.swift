import SwiftUI

struct AccountDeletionSheet: View {
    @Environment(AuthSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var editing: Bool
    @State private var password = ""
    @State private var removeDownloads = false
    @State private var error: String?

    let account: AuthenticatedAccount
    let confirm: (String, Bool) async throws -> Void

    private var pending: Bool { session.pendingRemoval != nil }
    private var needsPassword: Bool { account.provider == .password }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KraxlerDesign.sectionSpacing) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(pending ? "Finish deleting account" : "Delete account?")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    if let email = account.email {
                        Text(verbatim: email).font(.subheadline.weight(.medium))
                    }
                }
                Text("This permanently removes your profile, preferences, saved routes and ticks.")
                    .foregroundStyle(.secondary)

                if needsPassword {
                    SecureField("Current password", text: $password)
                        .textContentType(.password)
                        .focused($editing)
                        .padding(.horizontal)
                        .frame(minHeight: KraxlerDesign.controlSize)
                        .background(.quaternary, in: .rect(cornerRadius: KraxlerDesign.compactRadius))
                        .submitLabel(.done)
                        .onSubmit { editing = false }
                        .accessibilityIdentifier("delete-password")
                }
                Toggle("Remove downloaded areas from this iPhone", isOn: $removeDownloads)
                    .font(.subheadline)
                    .tint(KraxlerDesign.accent)
                    .accessibilityIdentifier("delete-downloads")

                if let error {
                    Text(error).font(.subheadline).foregroundStyle(KraxlerDesign.downloadError)
                        .accessibilityIdentifier("delete-error")
                }

                VStack(spacing: KraxlerDesign.cardContentGap) {
                    Button(role: .destructive) {
                        editing = false
                        Task { await submit() }
                    } label: {
                        Group {
                            if session.deleting { ProgressView() }
                            else { Text(pending ? "Try again" : "Delete account") }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
                    .disabled(needsPassword && password.isEmpty)
                    .accessibilityIdentifier("delete-confirm")

                    Button(pending ? "Sign out" : "Cancel") {
                        if pending {
                            do { try session.signOut() }
                            catch { self.error = "Couldn’t sign out. Try again." }
                        } else { dismiss() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("delete-cancel")
                }
            }
            .disabled(session.deleting)
            .padding(KraxlerDesign.pagePadding)
            .padding(.top, KraxlerDesign.controlSpacing)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.immediately)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(needsPassword ? 420 : 360), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.thinMaterial)
        .interactiveDismissDisabled(session.deleting || pending)
        .onAppear { removeDownloads = session.pendingRemoval ?? false }
    }

    private func submit() async {
        error = nil
        do {
            try await confirm(password, removeDownloads)
        } catch AuthenticationClientError.cancelled {
            return
        } catch VerificationFailure.wrongPassword {
            password = ""
            error = "Incorrect password."
        } catch APIClientError.httpStatus(409) {
            error = "A save is still in progress. Try again shortly."
        } catch VerificationFailure.offline {
            error = "Check your internet connection."
        } catch VerificationFailure.throttled {
            error = "Too many attempts. Try again later."
        } catch {
            self.error = pending ? "Deletion incomplete. Please try again."
                : "Couldn’t confirm your identity. Please try again."
        }
    }
}
