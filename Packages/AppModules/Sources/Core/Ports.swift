import Foundation

/// Sign-in and session state. Implemented by a backend adapter; features depend only on this.
public protocol AuthService: Sendable {
    /// The user of the locally stored session, if any. Does not touch the network.
    func currentUser() async -> UserID?
    /// Emits the signed-in user (or `nil`) whenever the session changes, e.g. after sign-out or
    /// when the server revokes the session.
    func sessionUpdates() -> AsyncStream<UserID?>
    /// Sends a one-time code. Succeeds identically whether or not an account exists.
    func requestCode(for email: EmailAddress) async throws(AuthError)
    func signIn(email: EmailAddress, code: OneTimeCode) async throws(AuthError) -> UserID
    /// Creates the account on first use.
    func signIn(with credential: AppleCredential) async throws(AuthError) -> UserID
    func signOut() async throws(AuthError)
    /// Deletes the signed-in account for good and ends the local session.
    /// - Parameter appleAuthorizationCode: From a Sign in with Apple request made just now; only
    ///   needed after `appleConfirmationRequired`.
    func deleteAccount(appleAuthorizationCode: String?) async throws(AccountDeletionError)
}

public protocol HouseholdRepository: Sendable {
    /// The household the signed-in user belongs to, or `nil` if they have none yet.
    func currentHousehold() async throws(RepositoryError) -> Household?
    /// Creates a household with the caller as owner, atomically.
    func createHousehold(named name: HouseholdName) async throws(RepositoryError) -> Household
    /// How the signed-in member is shown to the others.
    func setMemberName(_ name: MemberName) async throws(RepositoryError)
    /// Joins the household of an invite code. `false` for a code that is wrong, used or expired;
    /// the server does not say which.
    func join(code: String, memberName: MemberName?) async throws(RepositoryError) -> Bool
    /// Creates a single-use code and voids the previous one. Owners and admins only.
    func createInvite() async throws(RepositoryError) -> HouseholdInvite
    /// Takes the signed-in member out; the last person takes the household along.
    func leave() async throws(RepositoryError)
    func removeMember(_ member: UserID) async throws(RepositoryError)
    func setRole(_ role: HouseholdRole, of member: UserID) async throws(RepositoryError)
}

/// The shared data of the signed-in user's household.
public protocol HouseholdDataRepository: Sendable {
    /// Everything at once, or `nil` when the user has no household.
    func snapshot() async throws(RepositoryError) -> HouseholdSnapshot?
    /// Every expense the user may see; the snapshot only holds the recent ones.
    func allExpenses() async throws(RepositoryError) -> [ExpenseRecord]
    /// Applies the changes in order. Sending the same ones again changes nothing.
    func apply(_ changes: [HouseholdChange], to household: UUID) async throws(RepositoryError)
}

/// What the app last knew about a household and what it still has to send, kept on the device.
public struct CachedHousehold: Codable, Equatable, Sendable {
    public var snapshot: HouseholdSnapshot
    public var unsent: [HouseholdChange]

    public init(snapshot: HouseholdSnapshot, unsent: [HouseholdChange]) {
        self.snapshot = snapshot
        self.unsent = unsent
    }
}

public protocol HouseholdCache: Sendable {
    func load(for user: UserID) async -> CachedHousehold?
    func save(_ household: CachedHousehold, for user: UserID) async
    func clear() async
}

public protocol ShoppingListRepository: Sendable {
    /// Newest first.
    func items(
        in household: HouseholdID, page: PageRequest
    ) async throws(RepositoryError) -> [ShoppingItem]
    /// Idempotent per `draft.id`: resending the same draft never creates a duplicate.
    func add(
        _ draft: ShoppingItemDraft, to household: HouseholdID
    ) async throws(RepositoryError) -> ShoppingItem
}
