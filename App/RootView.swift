import AuthFeature
import DashboardFeature
import DesignSystem
import HouseholdFeature
import SwiftUI

/// Shows the screen the root model selects. Each screen gets its own navigation stack.
struct RootView: View {
    let root: RootModel

    var body: some View {
        content
            .animation(.smooth, value: root.screen)
            .selectsAmountsOnEditing()
            .task { await root.start() }
            .task { await root.observeSession() }
    }

    @ViewBuilder
    private var content: some View {
        switch root.screen {
        case .launching, .loadingHousehold:
            VStack(spacing: 24) {
                MonduoLogo(.symbol)
                    .frame(height: 72)
                    .accessibilityHidden(true)
                ProgressView()
                    .accessibilityLabel(Text("root.loading"))
            }
            .monduoScreen()
        case .signIn(let model):
            NavigationStack { SignInView(model: model) }
                .task { await PaymentReminders.cancelAll() }
        case .householdFailed(let error):
            NavigationStack {
                ContentUnavailableView {
                    Label {
                        Text("root.householdFailed.title")
                    } icon: {
                        Image(systemName: "house")
                    }
                } description: {
                    Text(error.userMessage)
                } actions: {
                    Button {
                        Task { await root.retryHousehold() }
                    } label: {
                        Text("action.retry", bundle: .designSystem)
                            .prominentButtonLabel()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .monduoScreen()
                .toolbar { AccountMenu(root: root) }
            }
        case .createHousehold(let model):
            NavigationStack {
                CreateHouseholdView(model: model)
                    .toolbar { AccountMenu(root: root) }
            }
            .task { await PaymentReminders.cancelAll() }
        case .household(let session):
            MainTabs(session: session, backups: root.backups) { AccountSection(root: root) }
                .locksWithFaceID()
                // A different household starts with fresh tabs.
                .id(ObjectIdentifier(session))
        }
    }
}

/// Privacy, support, sign-out and account deletion before there is a household.
private struct AccountMenu: ToolbarContent {
    let root: RootModel
    @State private var deletion: DeleteAccountModel?

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                AccountLinks(root: root)
                DeleteAccountButton(root: root, deletion: $deletion)
            } label: {
                Label("root.account", systemImage: "person.crop.circle")
            }
            .modifier(AccountDialogs(root: root, deletion: $deletion))
        }
    }
}

/// The same actions as rows of the settings.
private struct AccountSection: View {
    let root: RootModel
    @State private var deletion: DeleteAccountModel?

    var body: some View {
        Section("root.account") {
            AccountLinks(root: root)
            // On one row, not on the section: a list applies a section's modifiers to every row,
            // and several sheets sharing one binding dismiss each other.
            DeleteAccountButton(root: root, deletion: $deletion)
                .modifier(AccountDialogs(root: root, deletion: $deletion))
        }
    }
}

private struct AccountLinks: View {
    let root: RootModel

    var body: some View {
        Link(destination: MonduoLinks.privacyPolicy) {
            Label("root.privacy", systemImage: "hand.raised")
        }
        .monduoAction()
        Link(destination: MonduoLinks.support) {
            Label("root.support", systemImage: "questionmark.circle")
        }
        .monduoAction()
        Button("root.signOut", systemImage: "rectangle.portrait.and.arrow.right") {
            Task { await root.signOut() }
        }
        .monduoAction()
    }
}

private struct DeleteAccountButton: View {
    let root: RootModel
    @Binding var deletion: DeleteAccountModel?

    var body: some View {
        Button("root.deleteAccount", systemImage: "trash", role: .destructive) {
            deletion = root.makeDeleteAccountModel()
        }
        .monduoAction(role: .destructive)
    }
}

private struct AccountDialogs: ViewModifier {
    let root: RootModel
    @Binding var deletion: DeleteAccountModel?

    func body(content: Content) -> some View {
        content
            .sheet(
                isPresented: Binding(
                    get: { deletion != nil }, set: { if !$0 { deletion = nil } })
            ) {
                if let deletion { DeleteAccountView(model: deletion) }
            }
            .alert(
                Text("root.signOutFailed.title"),
                isPresented: Binding(
                    get: { root.signOutError != nil },
                    set: { if !$0 { root.dismissSignOutError() } })
            ) {
                Button("root.ok", role: .cancel) { root.dismissSignOutError() }
            } message: {
                Text(root.signOutError?.userMessage ?? "")
            }
            .alert(
                Text("root.unsentChanges.title"),
                isPresented: Bindable(root).asksToDiscardChanges
            ) {
                Button("root.unsentChanges.discard", role: .destructive) {
                    Task { await root.signOut(discardingChanges: true) }
                }
                Button("root.unsentChanges.stay", role: .cancel) {}
            } message: {
                Text("root.unsentChanges.message")
            }
    }
}

/// Shown when the build lacks valid backend settings (e.g. Config/Local.xcconfig is missing).
struct MisconfiguredView: View {
    let problem: AppConfiguration.Invalid

    var body: some View {
        ContentUnavailableView {
            Label {
                Text("config.invalid.title")
            } icon: {
                Image(systemName: "wrench.and.screwdriver")
            }
        } description: {
            Text("config.invalid.description")
        }
        .monduoScreen()
    }
}
