import Core
import Foundation

actor FakeAuth: AuthService {
    var user: UserID?
    private(set) var signOutCount = 0
    var deletion: Result<Void, AccountDeletionError> = .success(())
    private(set) var deletionCodes: [String?] = []
    // Buffered from the start, so events emitted before anyone listens are not lost.
    private let updates: AsyncStream<UserID?>
    private let continuation: AsyncStream<UserID?>.Continuation

    init(user: UserID?) {
        self.user = user
        (updates, continuation) = AsyncStream<UserID?>.makeStream()
    }

    func currentUser() async -> UserID? { user }

    nonisolated func sessionUpdates() -> AsyncStream<UserID?> { updates }

    /// Simulates the server ending or changing the session.
    func emit(_ user: UserID?) {
        self.user = user
        continuation.yield(user)
    }

    func requestCode(for email: EmailAddress) async throws(AuthError) {}
    func signIn(email: EmailAddress, code: OneTimeCode) async throws(AuthError) -> UserID {
        UserID(UUID())
    }
    func signIn(with credential: AppleCredential) async throws(AuthError) -> UserID {
        UserID(UUID())
    }
    /// The phone forgets the session, but the server cannot be told.
    var isOffline = false
    func goOffline() { isOffline = true }
    func signOut() async throws(AuthError) {
        signOutCount += 1
        if isOffline {
            emit(nil)
            throw .offline
        }
        emit(nil)
    }
    func deleteAccount(appleAuthorizationCode: String?) async throws(AccountDeletionError) {
        deletionCodes.append(appleAuthorizationCode)
        try deletion.get()
        emit(nil)
    }
}

actor FakeHouseholds: HouseholdRepository {
    func currentHousehold() async throws(RepositoryError) -> Household? { nil }

    func createHousehold(named name: HouseholdName) async throws(RepositoryError) -> Household {
        Household(id: HouseholdID(UUID()), name: name)
    }

    func setMemberName(_ name: MemberName) async throws(RepositoryError) {}
    func join(code: String, memberName: MemberName?) async throws(RepositoryError) -> Bool { false }
    func createInvite() async throws(RepositoryError) -> HouseholdInvite { throw .forbidden }
    func leave() async throws(RepositoryError) {}
    func removeMember(_ member: UserID) async throws(RepositoryError) {}
    func setRole(_ role: HouseholdRole, of member: UserID) async throws(RepositoryError) {}
}

actor FakeHouseholdData: HouseholdDataRepository {
    var result: Result<HouseholdSnapshot?, RepositoryError>
    private(set) var loads = 0

    init(_ result: Result<HouseholdSnapshot?, RepositoryError>) { self.result = result }

    func set(_ result: Result<HouseholdSnapshot?, RepositoryError>) { self.result = result }

    /// Holds answers back until `open()`, like a slow connection.
    private var isSlow = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func slowDown() { isSlow = true }
    func open() {
        isSlow = false
        waiting.forEach { $0.resume() }
        waiting = []
    }

    func snapshot() async throws(RepositoryError) -> HouseholdSnapshot? {
        loads += 1
        let answer = result
        if isSlow { await withCheckedContinuation { waiting.append($0) } }
        return try answer.get()
    }

    func allExpenses() async throws(RepositoryError) -> [ExpenseRecord] { [] }

    func apply(
        _ changes: [HouseholdChange], to household: UUID
    ) async throws(RepositoryError) { _ = try result.get() }
}

struct NoBackups: BackupStorage {
    func files() async throws(BackupError) -> [BackupFile] { throw .unavailable }
    func save(_ data: Data, as name: String) async throws(BackupError) { throw .unavailable }
    func read(_ file: BackupFile) async throws(BackupError) -> Data { throw .unavailable }
    func delete(_ file: BackupFile) async throws(BackupError) { throw .unavailable }
}
