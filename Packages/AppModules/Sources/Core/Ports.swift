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
    /// Optional: files written by earlier versions do not have it and must still open.
    public var purchases: [Purchase]?

    public init(
        snapshot: HouseholdSnapshot, unsent: [HouseholdChange], purchases: [Purchase]? = nil
    ) {
        self.snapshot = snapshot
        self.unsent = unsent
        self.purchases = purchases
    }
}

/// How often a product was bought on this device, to offer it again.
public struct Purchase: Codable, Equatable, Sendable {
    public var name: String
    public var count: Int
    public var lastBought: Date
    /// How much was bought the last time, as written on the list.
    public var quantity: String?

    public init(
        name: String, count: Int = 1, lastBought: Date = .now, quantity: String? = nil
    ) {
        self.name = name
        self.count = count
        self.lastBought = lastBought
        self.quantity = quantity
    }
}

public protocol HouseholdCache: Sendable {
    /// Nil when nothing is stored for this user. Throws when there is something that cannot be read
    /// now, e.g. on a locked phone: it may hold unsent changes and must not be written over.
    func load(for user: UserID) async throws -> CachedHousehold?
    /// Throws when nothing was written, e.g. because the phone is full.
    func save(_ household: CachedHousehold, for user: UserID) async throws
    func clear() async
}

/// A copy of a household in the member's own cloud storage.
public struct BackupFile: Equatable, Sendable, Identifiable {
    public let name: String
    public let savedAt: Date

    public var id: String { name }

    public init(name: String, savedAt: Date) {
        self.name = name
        self.savedAt = savedAt
    }
}

public enum BackupError: Error, Equatable, Sendable {
    /// Nobody is signed in to iCloud, or iCloud Drive is off for the app.
    case unavailable
    /// The file was made by a later version of the app.
    case newerVersion
    /// The file is damaged or not a backup.
    case unreadable
    /// The household could not be read from the server first.
    case offline
    case failed
}

public protocol BackupStorage: Sendable {
    /// Newest first.
    func files() async throws(BackupError) -> [BackupFile]
    /// Replaces a file with the same name.
    func save(_ data: Data, as name: String) async throws(BackupError)
    func read(_ file: BackupFile) async throws(BackupError) -> Data
    func delete(_ file: BackupFile) async throws(BackupError)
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
