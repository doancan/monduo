import AuthenticationServices
import Core
import DesignSystem
import SwiftUI

/// Says what deletion means, then asks once more before doing it.
public struct DeleteAccountView: View {
    let model: DeleteAccountModel
    @Environment(\.dismiss) private var dismiss

    public init(model: DeleteAccountModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    DeleteAccountFacts()
                    DeleteAccountErrorLabel(error: model.error)
                }
                .labelReservedIconWidth(32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .monduoScreen()
            .navigationTitle(Text("deleteAccount.title", bundle: .module))
            .safeAreaInset(edge: .bottom) {
                DeleteAccountActions(model: model)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) {
                        dismiss()
                    } label: {
                        Text("deleteAccount.cancel", bundle: .module)
                    }
                    .disabled(model.isDeleting)
                }
            }
        }
        .interactiveDismissDisabled(model.isDeleting)
    }
}

private struct DeleteAccountFacts: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            DeleteAccountFact(symbol: "person.crop.circle.badge.xmark") {
                Text("deleteAccount.fact.account", bundle: .module)
            }
            DeleteAccountFact(symbol: "house") {
                Text("deleteAccount.fact.alone", bundle: .module)
            }
            DeleteAccountFact(symbol: "person.2") {
                Text("deleteAccount.fact.shared", bundle: .module)
            }
            DeleteAccountFact(symbol: "icloud") {
                Text("deleteAccount.fact.backups", bundle: .module)
            }
            DeleteAccountFact(symbol: "arrow.uturn.backward") {
                Text("deleteAccount.fact.final", bundle: .module)
            }
        }
    }
}

private struct DeleteAccountFact<Content: View>: View {
    let symbol: String
    @ViewBuilder let content: Content

    var body: some View {
        Label {
            content
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(Color.monduoSecondaryText)
        }
    }
}

private struct DeleteAccountErrorLabel: View {
    let error: AccountDeletionError?

    var body: some View {
        if let message {
            Label {
                Text(message)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
            }
            .font(.subheadline)
            .foregroundStyle(Color.monduoExpense)
        }
    }

    private var message: String? {
        switch error {
        case .ownerMustTransfer:
            String(localized: "deleteAccount.error.owner", bundle: .module)
        case .appleConfirmationRequired, .appleConfirmationFailed:
            String(localized: "deleteAccount.error.apple", bundle: .module)
        case .offline: AuthError.offline.userMessage
        case .unexpected: AuthError.unexpected.userMessage
        case nil: nil
        }
    }
}

private struct DeleteAccountActions: View {
    let model: DeleteAccountModel
    @Environment(\.authorizationController) private var authorizationController
    @State private var isConfirming = false

    var body: some View {
        Button(role: .destructive) {
            isConfirming = true
        } label: {
            HStack(spacing: 8) {
                if model.isDeleting {
                    ProgressView()
                }
                Text(
                    model.isDeleting ? "deleteAccount.deleting" : "deleteAccount.action",
                    bundle: .module)
            }
            .fontWeight(.semibold)
            .foregroundStyle(Color.monduoExpense)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .disabled(model.isDeleting)
        .confirmationDialog(
            Text("deleteAccount.confirm.title", bundle: .module),
            isPresented: $isConfirming, titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                Task { await model.delete(confirmWithApple: appleAuthorizationCode) }
            } label: {
                Text("deleteAccount.action", bundle: .module)
            }
        } message: {
            Text("deleteAccount.fact.final", bundle: .module)
        }
    }

    private func appleAuthorizationCode() async throws -> Data? {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        guard
            case .appleID(let credential) = try await authorizationController.performRequest(
                request)
        else { return nil }
        return credential.authorizationCode
    }
}
