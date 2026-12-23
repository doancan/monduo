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

    private let services: AppServices
    private var currentUser: UserID?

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
        currentUser = user
        await loadHousehold()
    }

    func retryHousehold() async {
        await loadHousehold()
    }

    func signOut() async {
        // What is still waiting belongs to this account and goes out before it is left.
        await screen.session?.refresh()
        do {
            try await services.auth.signOut()
            await services.cache.clear()
            signOutError = nil
            currentUser = nil
            showSignIn()
        } catch {
            signOutError = error
        }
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
        if let cached = await services.cache.load(for: user) {
            show(cached, for: user)
            return
        }
        screen = .loadingHousehold
        do {
            if let snapshot = try await services.householdData.snapshot() {
                show(CachedHousehold(snapshot: snapshot, unsent: []), for: user)
            } else {
                screen = .createHousehold(
                    CreateHouseholdModel(repository: services.households) { [weak self] _ in
                        Task { await self?.loadHousehold() }
                    })
            }
        } catch .notAuthenticated {
            currentUser = nil
            showSignIn()
        } catch {
            screen = .householdFailed(error)
        }
    }

    private func show(_ household: CachedHousehold, for user: UserID) {
        screen = .household(
            HouseholdSession(
                user: user, household: household, data: services.householdData,
                households: services.households, cache: services.cache
            ) { [weak self] in
                Task { await self?.loadHousehold() }
            })
    }

    private func showSignIn() {
        screen = .signIn(
            SignInModel(auth: services.auth) { [weak self] user in
                Task { await self?.didSignIn(user) }
            })
    }
}
