import Core
import Foundation
import Testing

@testable import Monduo

@MainActor
@Suite("Root flow", .timeLimit(.minutes(1)))
struct RootModelTests {
    let user = UserID(UUID())

    let cache = HouseholdFileCache(
        directory: .temporaryDirectory.appending(path: UUID().uuidString))

    func household() -> HouseholdSnapshot {
        HouseholdSnapshot(
            me: user.rawValue, household: .init(id: UUID(), name: "Yılmaz Ailesi"),
            members: [.init(userId: user.rawValue, role: .owner, displayName: "Elif")])
    }

    func makeRoot(auth: FakeAuth, households: FakeHouseholdData) -> RootModel {
        RootModel(
            services: AppServices(
                auth: auth, households: FakeHouseholds(), householdData: households, cache: cache,
                backups: NoBackups()))
    }

    /// Waits until the root reaches a screen matching `predicate` (state changes are async).
    func waitFor(_ root: RootModel, _ predicate: (RootModel.Screen) -> Bool) async {
        while !predicate(root.screen) { await Task.yield() }
    }

    @Test func withoutASessionTheUserSignsIn() async {
        let root = makeRoot(auth: FakeAuth(user: nil), households: FakeHouseholdData(.success(nil)))

        await root.start()

        #expect(root.screen.isSignIn)
    }

    @Test func aSignedInUserWithoutAHouseholdCreatesOne() async {
        let root = makeRoot(
            auth: FakeAuth(user: user), households: FakeHouseholdData(.success(nil)))

        await root.start()

        #expect(root.screen.isCreateHousehold)
    }

    @Test func aSignedInMemberSeesTheHousehold() async throws {
        let home = household()
        let root = makeRoot(
            auth: FakeAuth(user: user), households: FakeHouseholdData(.success(home)))

        await root.start()

        #expect(root.screen.session?.householdID == home.household.id)
    }

    @Test func aFailedHouseholdLoadCanBeRetried() async throws {
        let households = FakeHouseholdData(.failure(.offline))
        let root = makeRoot(auth: FakeAuth(user: user), households: households)
        await root.start()
        #expect(root.screen == .householdFailed(.offline))

        let home = household()
        await households.set(.success(home))
        await root.retryHousehold()

        #expect(root.screen.session?.householdID == home.household.id)
    }

    @Test func signingInLoadsTheHousehold() async throws {
        let home = household()
        let root = makeRoot(
            auth: FakeAuth(user: nil), households: FakeHouseholdData(.success(home)))
        await root.start()

        await root.didSignIn(user)

        #expect(root.screen.session?.householdID == home.household.id)
    }

    @Test func aHouseholdKnownOnTheDeviceOpensWithoutTheServer() async {
        let home = household()
        await cache.save(CachedHousehold(snapshot: home, unsent: []), for: user)
        let households = FakeHouseholdData(.failure(.offline))
        let root = makeRoot(auth: FakeAuth(user: user), households: households)

        await root.start()

        #expect(root.screen.session?.householdID == home.household.id)
        #expect(await households.loads == 0)
    }

    /// Opening with an empty queue would write over changes that were never sent.
    @Test func unsentChangesSurviveACacheThatCannotBeReadNow() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let cache = HouseholdFileCache(directory: directory)
        let waiting = CachedHousehold(snapshot: household(), unsent: [.rename("Elif")])
        await cache.save(waiting, for: user)
        let path = directory.appending(path: "household.json").path
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: path)
        let root = RootModel(
            services: AppServices(
                auth: FakeAuth(user: user), households: FakeHouseholds(),
                householdData: FakeHouseholdData(.success(household())), cache: cache,
                backups: NoBackups()))

        await root.start()

        #expect(root.screen.session == nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        #expect(try await cache.load(for: user)?.unsent == waiting.unsent)
    }

    @Test func aHouseholdOfAnotherAccountIsNotOpened() async {
        await cache.save(CachedHousehold(snapshot: household(), unsent: []), for: UserID(UUID()))
        let root = makeRoot(
            auth: FakeAuth(user: user), households: FakeHouseholdData(.success(nil)))

        await root.start()

        #expect(root.screen.isCreateHousehold)
    }

    @Test func losingTheSessionReturnsToSignIn() async throws {
        let auth = FakeAuth(user: user)
        let root = makeRoot(auth: auth, households: FakeHouseholdData(.success(household())))
        await root.start()
        let listening = Task { await root.observeSession() }

        await auth.emit(nil)
        await waitFor(root) { $0.isSignIn }

        listening.cancel()
        #expect(root.screen.isSignIn)
    }

    @Test func theInitialSessionEventDoesNotReloadTheHousehold() async throws {
        let auth = FakeAuth(user: user)
        let households = FakeHouseholdData(.success(household()))
        let root = makeRoot(auth: auth, households: households)
        await root.start()
        let listening = Task { await root.observeSession() }

        await auth.emit(user)
        await auth.emit(nil)
        await waitFor(root) { $0.isSignIn }

        listening.cancel()
        #expect(await households.loads == 1)
    }

    @Test func signingOutEndsTheSession() async throws {
        let auth = FakeAuth(user: user)
        let root = makeRoot(auth: auth, households: FakeHouseholdData(.success(household())))
        await root.start()

        await root.signOut()

        #expect(await auth.signOutCount == 1)
        #expect(try await cache.load(for: user) == nil)
        #expect(root.screen.isSignIn)
    }

    @Test func signingOutOfflineStillClearsThePhone() async throws {
        let auth = FakeAuth(user: user)
        let root = makeRoot(auth: auth, households: FakeHouseholdData(.success(household())))
        await root.start()
        await auth.goOffline()

        await root.signOut()

        #expect(try await cache.load(for: user) == nil)
        #expect(root.screen.isSignIn)
        #expect(root.signOutError == nil)
    }

    @Test func unsentChangesAreNotThrownAwayWithoutAsking() async throws {
        let auth = FakeAuth(user: user)
        let data = FakeHouseholdData(.success(household()))
        let waiting = CachedHousehold(snapshot: household(), unsent: [.rename("Elif")])
        await cache.save(waiting, for: user)
        await data.set(.failure(.offline))
        let root = makeRoot(auth: auth, households: data)
        await root.start()

        await root.signOut()
        #expect(root.asksToDiscardChanges)
        #expect(await auth.signOutCount == 0)

        await root.signOut(discardingChanges: true)
        #expect(root.screen.isSignIn)
        #expect(try await cache.load(for: user) == nil)
    }

    @Test func deletingTheAccountReturnsToSignIn() async throws {
        let auth = FakeAuth(user: user)
        let root = makeRoot(auth: auth, households: FakeHouseholdData(.success(household())))
        await root.start()

        await root.makeDeleteAccountModel().delete { nil }

        #expect(await auth.deletionCodes.count == 1)
        #expect(root.screen.isSignIn)
    }
}
