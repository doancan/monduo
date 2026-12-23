import Core
import Foundation
import Observation

/// Keeps the store and the server in step.
///
/// The screens only change the store. After every change the session compares it with what the
/// server was last told, queues the difference and sends it. The queue lives on the device, so
/// changes made without a connection are sent later, also after a restart.
@Observable
public final class HouseholdSession {
    let store: HouseholdStore
    /// Changes are waiting for a connection.
    private(set) var isOffline = false
    /// A change the server refused; the screen shows its own version again.
    var failure: RepositoryError?

    @ObservationIgnored private let user: UserID
    @ObservationIgnored private let data: any HouseholdDataRepository
    @ObservationIgnored private let households: any HouseholdRepository
    @ObservationIgnored private let cache: any HouseholdCache
    @ObservationIgnored private let onGone: () -> Void
    @ObservationIgnored private let settleTime: Duration

    /// The store as the server will know it once `unsent` has arrived.
    @ObservationIgnored private var known: HouseholdSnapshot
    @ObservationIgnored private var unsent: [HouseholdChange]
    @ObservationIgnored private var isSending = false
    @ObservationIgnored private var pendingCollection: Task<Void, Never>?
    @ObservationIgnored private var unexpectedFailures = 0

    /// - Parameters:
    ///   - settleTime: How long to wait for more changes before sending, e.g. while a stepper is
    ///     being tapped.
    ///   - onGone: Called when the user no longer belongs to the household.
    public init(
        user: UserID, household: CachedHousehold, data: any HouseholdDataRepository,
        households: any HouseholdRepository, cache: any HouseholdCache,
        settleTime: Duration = .milliseconds(400), onGone: @escaping () -> Void
    ) {
        self.user = user
        self.data = data
        self.households = households
        self.cache = cache
        self.settleTime = settleTime
        self.onGone = onGone
        store = HouseholdStore(household.snapshot)
        known = store.snapshot
        unsent = household.unsent
        observe()
    }

    public var householdID: UUID { store.householdID }

    /// Sends what is waiting, then takes over what the others changed.
    public func refresh() async {
        await collectAndSend()
        guard unsent.isEmpty, !isSending else { return }
        do {
            guard let snapshot = try await data.snapshot() else {
                await cache.clear()
                onGone()
                return
            }
            isOffline = false
            // Something was changed while the answer was on its way: that comes first.
            guard unsent.isEmpty, !isSending, store.snapshot == known else { return }
            take(snapshot)
            await persist()
        } catch .offline {
            isOffline = true
        } catch {
            // The next refresh tries again; what is on the screen stays usable.
        }
    }

    // MARK: Changes

    private func observe() {
        withObservationTracking {
            _ = store.snapshot
        } onChange: { [weak self] in
            // Called just before the change: look at the store afterwards.
            Task { @MainActor in self?.scheduleCollection() }
        }
    }

    private func scheduleCollection() {
        observe()
        pendingCollection?.cancel()
        pendingCollection = Task { [weak self, settleTime] in
            try? await Task.sleep(for: settleTime)
            guard !Task.isCancelled else { return }
            await self?.collectAndSend()
        }
    }

    /// Queues what changed in the store and sends the queue.
    func collectAndSend() async {
        let current = store.snapshot
        if current != known {
            unsent += current.changes(from: known)
            known = current
            await persist()
        }
        await send()
    }

    private func send() async {
        guard !isSending else { return }
        isSending = true
        defer { isSending = false }

        while !unsent.isEmpty {
            let batch = unsent
            do {
                try await data.apply(batch, to: store.householdID)
                finish(batch.count)
            } catch .offline {
                isOffline = true
                return
            } catch .notAuthenticated {
                // The session observer shows the sign-in screen; the queue waits on the device.
                return
            } catch .unexpected where unexpectedFailures < 5 {
                unexpectedFailures += 1
                return
            } catch {
                await sendOneByOne(batch)
            }
            await persist()
        }
    }

    /// The server refused something in the batch: everything else still has to arrive.
    private func sendOneByOne(_ batch: [HouseholdChange]) async {
        var refusal: RepositoryError?
        for change in batch {
            do {
                try await data.apply([change], to: store.householdID)
            } catch .offline {
                isOffline = true
                return
            } catch {
                refusal = error
            }
            finish(1)
        }
        guard let refusal else { return }
        failure = refusal
        if let snapshot = try? await data.snapshot(), unsent.isEmpty, store.snapshot == known {
            take(snapshot)
        }
    }

    private func finish(_ count: Int) {
        unsent.removeFirst(min(count, unsent.count))
        unexpectedFailures = 0
        isOffline = false
    }

    private func take(_ snapshot: HouseholdSnapshot) {
        store.load(snapshot)
        known = store.snapshot
    }

    private func persist() async {
        await cache.save(CachedHousehold(snapshot: known, unsent: unsent), for: user)
    }

    // MARK: Family

    var canInvite: Bool { myRole != .member }
    var canManage: Bool { myRole == .owner }
    private var myRole: HouseholdRole { HouseholdRole(title: store.me.role) }

    func createInvite() async throws(RepositoryError) -> HouseholdInvite {
        try await households.createInvite()
    }

    func setRole(_ role: HouseholdRole, of member: Member) async {
        await manage { () throws(RepositoryError) in
            try await households.setRole(role, of: UserID(member.id))
        }
    }

    func remove(_ member: Member) async {
        await manage { () throws(RepositoryError) in
            try await households.removeMember(UserID(member.id))
        }
    }

    func leave() async {
        await collectAndSend()
        do {
            try await households.leave()
            await cache.clear()
            onGone()
        } catch {
            failure = error
        }
    }

    private func manage(_ action: () async throws(RepositoryError) -> Void) async {
        do {
            try await action()
            await refresh()
        } catch {
            failure = error
        }
    }
}
