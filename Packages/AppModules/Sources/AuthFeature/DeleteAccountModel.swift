import Core
import Foundation
import Observation

/// Deleting the account from inside the app (FR-007).
@Observable
public final class DeleteAccountModel {
    public private(set) var isDeleting = false
    public private(set) var error: AccountDeletionError?
    /// The server asked for a fresh Sign in with Apple before deleting.
    public private(set) var needsApple = false

    private let auth: any AuthService
    private let onDeleted: () -> Void

    public init(auth: any AuthService, onDeleted: @escaping () -> Void) {
        self.auth = auth
        self.onDeleted = onDeleted
    }

    public func delete(appleAuthorizationCode: Data? = nil) async {
        guard !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }
        error = nil
        do {
            try await auth.deleteAccount(
                appleAuthorizationCode: appleAuthorizationCode.flatMap {
                    String(data: $0, encoding: .utf8)
                })
            onDeleted()
        } catch .appleConfirmationRequired {
            needsApple = true
        } catch {
            self.error = error
        }
    }

    /// Apple's sheet ended without a code, other than by the user closing it.
    public func appleConfirmationFailed() {
        error = .appleConfirmationFailed
    }
}
