import AuthFeature
import Core
import DashboardFeature
import HouseholdFeature
import Observation

/// Decides which top-level screen is shown: sign-in, household setup, or the household itself.
/// Owns the feature models it creates, so each keeps its state while its screen is visible.
@Observable
final class RootModel {
    enum Screen: Equatable {
        case launching
        case signIn(SignInModel)
        case loadingHousehold
        case householdFailed(RepositoryError)
        case createHousehold(CreateHouseholdModel)
        case household(HouseholdSession)

        static func == (lhs: Screen, rhs: Screen) -> Bool {
            switch (lhs, rhs) {
            case (.launching, .launching), (.loadingHousehold, .loadingHousehold): true
            case (.signIn(let a), .signIn(let b)): a === b
            case (.householdFailed(let a), .householdFailed(let b)): a == b
            case (.createHousehold(let a), .createHousehold(let b)): a === b
            case (.household(let a), .household(let b)): a === b
            default: false
            }
        }

        var isSignIn: Bool {
            if case .signIn = self { true } else { false }
        }

        var isCreateHousehold: Bool {
            if case .createHousehold = self { true } else { false }
        }

        var session: HouseholdSession? {
            if case .household(let session) = self { session } else { nil }
        }
    }

    private(set) var screen = Screen.launching
    private(set) var signOutError: AuthError?
    /// Signing out now would lose changes that have not reached the server.
    var asksToDiscardChanges = false

    private let services: AppServices
    private var currentUser: UserID?
    /// Grows with every load and sign-out, to recognise answers that arrive too late.
    private var loads = 0
    /// The device holds a household that cannot be read now, perhaps with unsent changes.
    private var isCacheUnreadable = false

    var backups: any BackupStorage { services.backups }

    init(services: AppServices) {
        self.services = services
    }

    /// Restores the stored session and routes to the first screen.
    func start() async {
        currentUser = await services.auth.currentUser()
        if currentUser == nil {
            showSignIn()
        } else {
            await loadHousehold()
        }
    }

    /// Follows session changes for the app's lifetime (e.g. the server revoking the session).
    func observeSession() async {
        for await user in services.auth.sessionUpdates() where user != currentUser {
            currentUser = user
            if user == nil {
                showSignIn()
            } else {
                await loadHousehold()
            }
        }
    }

    func didSignIn(_ user: UserID) async {
        // The session announces the same sign-in; whichever comes first loads the household.
        guard user != currentUser else { return }
        currentUser = user
        await loadHousehold()
    }

    func retryHousehold() async {
        await loadHousehold()
    }

    func signOut(discardingChanges: Bool = false) async {
        if isCacheUnreadable, !discardingChanges {
            asksToDiscardChanges = true
            return
        }
        let session = screen.session
        if let session {
            // What is still waiting belongs to this account and goes out before it is left.
            guard await session.sendPending() || discardingChanges else {
                asksToDiscardChanges = true
                return
            }
            await session.close()
        }
        do {
            try await services.auth.signOut()
        } catch {
            // Without a connection the phone is signed out all the same.
            guard await services.auth.currentUser() == nil else {
                session?.reopen()
                signOutError = error
                return
            }
        }
        await services.cache.clear()
        signOutError = nil
        currentUser = nil
        showSignIn()
    }

    func makeDeleteAccountModel() -> DeleteAccountModel {
        DeleteAccountModel(auth: services.auth) { [weak self] in
            guard let self else { return }
            currentUser = nil
            showSignIn()
            Task { await self.services.cache.clear() }
        }
    }

    func dismissSignOutError() {
        signOutError = nil
    }

    /// Opens the household from the device when it is known there, and asks the server otherwise.
    private func loadHousehold() async {
        guard let user = currentUser else { return showSignIn() }
        loads += 1
        let load = loads
        do {
            let cached = try await services.cache.load(for: user)
            guard load == loads else { return }
            isCacheUnreadable = false
            if let cached { return show(cached, for: user) }
        } catch {
            guard load == loads else { return }
            isCacheUnreadable = true
            screen = .householdFailed(.unexpected)
            return
        }
        screen = .loadingHousehold
        do {
            let snapshot = try await services.householdData.snapshot()
            guard load == loads else { return }
            if let snapshot {
                show(CachedHousehold(snapshot: snapshot, unsent: []), for: user)
            } else {
                screen = .createHousehold(
                    CreateHouseholdModel(repository: services.households) { [weak self] _ in
                        Task { await self?.loadHousehold() }
                    })
            }
        } catch {
            guard load == loads else { return }
            if error == .notAuthenticated {
                currentUser = nil
                showSignIn()
            } else {
                screen = .householdFailed(error)
            }
        }
    }

    private func show(_ household: CachedHousehold, for user: UserID) {
        if let session = screen.session { Task { await session.close() } }
        screen = .household(
            HouseholdSession(
                user: user, household: household, data: services.householdData,
                households: services.households, cache: services.cache
            ) { [weak self] in
                Task { await self?.loadHousehold() }
            })
    }

    private func showSignIn() {
        loads += 1
        isCacheUnreadable = false
        // The next user must not send or receive anything through the old session.
        if let session = screen.session { Task { await session.close() } }
        screen = .signIn(
            SignInModel(
                auth: services.auth, offersEmail: AppConfiguration.offersEmailSignIn
            ) { [weak self] user in
                Task { await self?.didSignIn(user) }
            })
    }
}
