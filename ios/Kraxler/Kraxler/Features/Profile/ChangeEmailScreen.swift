import SwiftUI

struct ChangeEmailScreen: View {
    let current: String

    @Environment(AuthSession.self) private var session
    @Environment(\.cardSections) private var sections
    @Environment(\.mapCardActions) private var cardActions
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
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
                    address = pending
                    editing = true
                    focused = .password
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
        .onChange(of: focused) { if focused != nil { cardActions?.expand() } }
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
                .disabled(session.sendingLink)
                .accessibilityIdentifier("change-email-address")
        }
        .listRowBackground(sections.group)
        Section("Current password") {
            SecureField("Password", text: $password)
                .textContentType(.password)
                .focused($focused, equals: .password)
                .disabled(session.sendingLink)
                .accessibilityIdentifier("change-email-password")
        }
        .listRowBackground(sections.group)
        VStack(spacing: 12) {
            if let failure = session.verificationError {
                Text(failure.localizedDescription)
                    .foregroundStyle(failure == .recentLogin ? Color.secondary : Color.red)
                    .font(.subheadline)
            }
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
                .buttonStyle(KraxlerPrimaryButtonStyle(prominent: true))
                .disabled(!EmailVerificationState.isNewAddress(address, current: current)
                          || session.sendingLink || seconds > 0 || password.isEmpty)
                .accessibilityIdentifier("change-email-send")
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    private func send(to destination: String) async {
        let credential = password
        password = ""
        focused = nil
        await session.sendVerification(to: destination, password: credential)
        if session.verificationError == .recentLogin || session.verificationError == .wrongPassword {
            address = destination
            focused = .password
        } else if session.verificationError == nil {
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
