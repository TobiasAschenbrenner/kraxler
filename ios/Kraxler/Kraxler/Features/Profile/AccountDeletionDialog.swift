import SwiftUI

struct AccountDeletionDialog: View {
    @Environment(AuthSession.self) private var session
    @State private var removeDownloads = false

    let offlineCount: Int
    let confirm: (Bool) async -> Void

    private var needsSignIn: Bool { session.deletionProblem == .signIn }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content.fixedSize(horizontal: false, vertical: true)
            ScrollView { content }
                .scrollBounceBehavior(.basedOnSize)
        }
        .background {
            RoundedRectangle(cornerRadius: 38)
                .fill(LinearGradient(colors: [.cyan.opacity(0.10), .clear, .white.opacity(0.05)],
                                     startPoint: .topTrailing, endPoint: .bottomLeading))
                .contentShape(.rect(cornerRadius: 38))
        }
        .kraxlerGlassSurface(cornerRadius: 38)
        .shadow(color: .black.opacity(0.18), radius: 32, y: 17)
        .frame(maxWidth: 362)
        .padding(.horizontal, 34)
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { session.cancelDeletionConfirmation() }
    }

    private var content: some View {
        VStack(spacing: 0) {
            Text("Delete account?")
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text("This permanently deletes your profile, photo, saved routes and ticks.")
                .foregroundStyle(.primary.opacity(0.86))
                .padding(.top, 10)
            if offlineCount > 0 {
                offlineChoice.padding(.top, 19)
            }

            if let problem = session.deletionProblem {
                Text(problem.message).font(.subheadline).foregroundStyle(KraxlerDesign.warning)
                    .padding(.top, KraxlerDesign.controlSpacing)
                    .accessibilityIdentifier("delete-error")
            }
            actions.padding(.top, 18)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .padding(.top, 28)
        .padding(.bottom, 20)
        .disabled(session.deleting)
    }

    private var offlineChoice: some View {
        VStack(spacing: 0) {
            Divider()
            Button {
                removeDownloads.toggle()
            } label: {
                Text(offlineCount == 1 ? "Also remove 1 offline area" : "Also remove \(offlineCount) offline areas")
            }
            .buttonStyle(OfflineChoiceStyle(selected: removeDownloads))
            .accessibilityAddTraits(removeDownloads ? .isSelected : [])
            .accessibilityIdentifier("delete-downloads")
            Divider()
        }
    }

    private var actions: some View {
        GlassEffectContainer(spacing: 0) {
            VStack(spacing: 10) {
                Button(role: needsSignIn ? nil : .destructive) {
                    if needsSignIn {
                        session.leaveDeletion()
                    } else {
                        Task { await confirm(removeDownloads) }
                    }
                } label: {
                    Text(needsSignIn ? "Sign in again" : "Delete account")
                        .opacity(session.deleting ? 0 : 1)
                        .overlay { if session.deleting { ProgressView().tint(.white) } }
                        .cardActionLabel()
                        .foregroundStyle(needsSignIn ? KraxlerDesign.actionColor : Color.white)
                        .glassEffect(
                            .regular.tint(needsSignIn ? nil : KraxlerDesign.warning).interactive(),
                            in: .capsule
                        )
                }
                .accessibilityIdentifier("delete-confirm")

                Button(action: session.cancelDeletionConfirmation) {
                    Text("Cancel")
                        .cardActionLabel()
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .accessibilityIdentifier("delete-cancel")
            }
            .buttonStyle(.plain)
        }
    }
}

private struct OfflineChoiceStyle: ButtonStyle {
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: KraxlerDesign.controlSpacing) {
            // Crossfade complete symbols so the check can never outlast its blue fill.
            ZStack {
                Image(systemName: "circle")
                    .foregroundStyle(.secondary)
                    .opacity(selected ? 0 : 1)
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(KraxlerDesign.actionColor)
                    .opacity(selected ? 1 : 0)
            }
            .font(.system(size: 24))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: selected)
            .accessibilityHidden(true)
            configuration.label
                .font(.callout.weight(.semibold))
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
