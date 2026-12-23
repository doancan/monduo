import AuthFeature
import DesignSystem
import HouseholdFeature
import ShoppingFeature
import SwiftUI

/// Shows the screen the root model selects. Each screen gets its own navigation stack.
struct RootView: View {
    let root: RootModel

    var body: some View {
        content
            .animation(.smooth, value: root.screen)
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
        case .householdFailed(let error):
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
        case .createHousehold(let model):
            NavigationStack {
                CreateHouseholdView(model: model)
                    .toolbar { AccountMenu(root: root) }
            }
        case .shoppingList(let model):
            NavigationStack {
                ShoppingListView(model: model)
                    .toolbar { AccountMenu(root: root) }
            }
        }
    }
}

/// Privacy, sign-out and account deletion, reachable from every signed-in screen.
private struct AccountMenu: ToolbarContent {
    let root: RootModel
    @State private var deletion: DeleteAccountModel?

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Link(destination: MonduoLinks.privacyPolicy) {
                    Label("root.privacy", systemImage: "hand.raised")
                }
                Button("root.signOut", systemImage: "rectangle.portrait.and.arrow.right") {
                    Task { await root.signOut() }
                }
                Divider()
                Button("root.deleteAccount", systemImage: "trash", role: .destructive) {
                    deletion = root.makeDeleteAccountModel()
                }
            } label: {
                Label("root.account", systemImage: "person.crop.circle")
            }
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
