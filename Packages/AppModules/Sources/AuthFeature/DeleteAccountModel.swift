import Core
import Foundation
import Observation

/// Deleting the account from inside the app (FR-007).
@Observable
public final class DeleteAccountModel {
    public private(set) var isDeleting = false
    public private(set) var error: AccountDeletionError?

    private let auth: any AuthService
    private let onDeleted: () -> Void

    public init(auth: any AuthService, onDeleted: @escaping () -> Void) {
        self.auth = auth
        self.onDeleted = onDeleted
    }

    /// - Parameter confirmWithApple: Shows Apple's sheet and returns its authorization code. Called
    ///   only when the server asks for it, so that one tap leads all the way to the deletion.
    public func delete(confirmWithApple: () async throws -> Data?) async {
        guard !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }
        error = nil
        do {
            try await requestDeletion(confirmWithApple: confirmWithApple)
            onDeleted()
        } catch {
            self.error = error
        }
    }

    private func requestDeletion(
        confirmWithApple: () async throws -> Data?
    ) async throws(AccountDeletionError) {
        do throws(AccountDeletionError) {
            try await auth.deleteAccount(appleAuthorizationCode: nil)
        } catch .appleConfirmationRequired {
            // Closing Apple's sheet counts as well: the member must know the account still exists.
            guard let code = try? await confirmWithApple() else { throw .appleConfirmationFailed }
            try await auth.deleteAccount(
                appleAuthorizationCode: String(data: code, encoding: .utf8))
        }
    }
}
