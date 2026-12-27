import SwiftUI

struct ChangeEmailScreen: View {
    let current: String

    @Environment(AuthSession.self) private var session
    @Environment(\.cardSections) private var sections
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var needsPassword = false
    @State private var password = ""
    @State private var editing = false
    @FocusState private var focused: Field?

    private enum Field { case address, password }

    private var pending: String? {
        editing ? nil : session.verification.replacement
    }

    var body: some View {
        Form {
            if let pending {
                EmailVerificationView(address: pending) {
                    await send(to: pending)
                }
                .listRowBackground(Color.clear)
                .id("email-top")
            } else {
                fields
            }
        }
        .cardScrolling(firstRow: "email-top")
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollingCardHeader {
            CardHeader {
                CardBackButton()
                Text("Change email")
                    .font(KraxlerDesign.navigationTitle)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                Color.clear.frame(width: KraxlerDesign.controlSize, height: 1)
            }
        }
        .cardBackNavigation(action: goBack)
        .containerBackground(.clear, for: .navigation)
        .toolbar(.hidden, for: .navigationBar)
        .cardInputFocus($focused, inactive: nil)
        .onChange(of: session.emailUpdated) { _, updated in if updated { dismiss() } }
        .onAppear { session.showChangeScreen(true) }
        .onChange(of: address) { if !session.sendingLink { session.clearEmailFeedback() } }
        .onChange(of: password) { if !password.isEmpty { session.clearEmailFeedback() } }
        .onDisappear {
            password = ""
            session.showChangeScreen(false)
        }
    }

    @ViewBuilder
    private var fields: some View {
        Section("Current email") {
            Text(current).foregroundStyle(.secondary).id("email-top")
        }
        .listRowBackground(sections.group)
        Section("New email") {
            TextField("Email", text: $address)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused, equals: .address)
                .dismissKeyboardOnOutsideTap(when: focused == .address)
                .onSubmit { focused = needsPassword ? .password : nil }
                .disabled(session.sendingLink)
                .accessibilityIdentifier("change-email-address")
        }
        .listRowBackground(sections.group)
        if needsPassword {
            Section("Current password") {
                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .focused($focused, equals: .password)
                    .dismissKeyboardOnOutsideTap(when: focused == .password)
                    .disabled(session.sendingLink)
                    .accessibilityIdentifier("change-email-password")
            }
            .listRowBackground(sections.group)
        }
        Section {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = session.verification.remaining(at: context.date)
                Button {
                    Task { await send(to: address) }
                } label: {
                    if session.sendingLink {
                        ProgressView()
                    } else if seconds > 0 {
                        Text(String(format: "Resend in 0:%02d", seconds)).monospacedDigit()
                    } else {
                        Text("Send verification link")
                    }
                }
                .buttonStyle(CardPrimaryActionStyle())
                .disabled(!EmailVerificationState.isNewAddress(address, current: current)
                          || session.sendingLink || seconds > 0 || (needsPassword && password.isEmpty))
                .accessibilityIdentifier("change-email-send")
            }
            .listRowInsets(EdgeInsets())
        } header: {
            if let failure = session.verificationError {
                Text(failure.localizedDescription)
                    .foregroundStyle(failure == .recentLogin ? Color.secondary : KraxlerDesign.warning)
                    .font(.subheadline)
                    .textCase(nil)
            }
        }
        .listSectionSpacing(KraxlerDesign.sectionGroupSpacing)
        .listRowBackground(Color.clear)
    }

    private func send(to destination: String) async {
        let credential = needsPassword ? password : nil
        password = ""
        focused = nil
        await session.sendVerification(to: destination, password: credential)
        if session.verificationError == .recentLogin || session.verificationError == .wrongPassword {
            address = destination
            editing = true
            needsPassword = true
            focused = .password
        } else if session.verificationError == nil {
            needsPassword = false
            editing = false
        }
    }

    private func goBack() {
        if let pending {
            address = pending
            editing = true
        } else {
            dismiss()
        }
        session.clearEmailFeedback()
    }
}
