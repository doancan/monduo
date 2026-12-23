/// Failures of the sign-in flow. Cases are deliberately coarse so the UI never reveals whether an
/// account exists for an email address.
public enum AuthError: Error, Equatable, Sendable {
    case invalidOrExpiredCode
    case rateLimited
    case offline
    case unexpected
}

public enum AccountDeletionError: Error, Equatable, Sendable {
    /// The account uses Sign in with Apple: a fresh authorization code is needed.
    case appleConfirmationRequired
    /// Apple did not accept the code, or it belongs to another Apple Account.
    case appleConfirmationFailed
    /// The user is the only owner of a household other people still use.
    case ownerMustTransfer
    case offline
    case unexpected
}

/// Failures of data access, independent of the backend behind the repository.
public enum RepositoryError: Error, Equatable, Sendable {
    case offline
    case notAuthenticated
    /// Signed in, but not allowed to touch this data (e.g. another household's rows).
    case forbidden
    /// MVP rule: a user belongs to at most one household.
    case alreadyInHousehold
    /// The only owner of a shared household has to hand it over first.
    case lastOwner
    case tooManyAttempts
    /// The server rejected the input (a constraint the client did not catch).
    case rejected
    case unexpected
}
