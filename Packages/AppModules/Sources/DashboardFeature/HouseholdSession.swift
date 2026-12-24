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
    /// The server could not be reached; changes wait on the device.
    private(set) var isOffline = false
    /// The device could not store the queue: closing the app now would lose what is not sent.
    private(set) var cannotSave = false
    /// A change the server refused; the screen shows its own version again.
    var failure: RepositoryError?
    /// A sheet is open that shows failures itself; an alert below it would stay hidden.
    var sheetShowsFailures = false

    @ObservationIgnored private let user: UserID
    @ObservationIgnored private let data: any HouseholdDataRepository
    @ObservationIgnored private let households: any HouseholdRepository
    @ObservationIgnored private let cache: any HouseholdCache
    @ObservationIgnored private let onGone: () -> Void
    @ObservationIgnored private let settleTime: Duration

    /// The store as the server will know it once `unsent` has arrived.
    @ObservationIgnored private var known: HouseholdSnapshot
    /// The store as it was last written to the phone.
    @ObservationIgnored private var saved: HouseholdSnapshot
    @ObservationIgnored private var unsent: [HouseholdChange]
    /// Grows with every queued change, to recognise answers that are older than one.
    @ObservationIgnored private var revision = 0
    /// How many changes the server refused since the start.
    @ObservationIgnored private var refusals = 0
    /// Products of this phone that another phone added first, with the one to use instead.
    @ObservationIgnored private var twins: [UUID: UUID] = [:]
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private var isClosed = false
    @ObservationIgnored private var pendingCollection: Task<Void, Never>?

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
        store.purchases = household.purchases ?? []
        known = store.snapshot
        saved = known
        unsent = household.unsent
        observe()
    }

    public var householdID: UUID { store.householdID }

    /// Sends what is waiting, then takes over what the others changed.
    public func refresh() async {
        store.follow()
        // The day may have changed since, also without a connection.
        store.recalculate()
        if cannotSave { await persist() }
        // The next one is due soon; sending now would end the offer to undo.
        guard store.undo?.isShared != true else { return }
        await collectAndSend()
        guard unsent.isEmpty, !isClosed else { return }
        let asked = revision
        do {
            guard let snapshot = try await data.snapshot() else { return await end() }
            isOffline = false
            take(snapshot, askedAt: asked)
            await persist()
        } catch .offline {
            isOffline = true
        } catch {
            // The next refresh tries again; what is on the screen stays usable.
        }
    }

    /// Sends what is waiting. False when something could not be sent and still waits.
    @discardableResult
    public func sendPending() async -> Bool {
        // Again for what was recorded while a request was on its way: the caller may close next.
        repeat {
            if store.undo?.isShared == true { store.undo = nil }
            await collectAndSend()
        } while !isClosed && unsent.isEmpty && store.snapshot != known
        return unsent.isEmpty
    }

    /// Stops sending and saving, e.g. because the user signs out. Waits for a request on its way.
    public func close() async {
        isClosed = true
        pendingCollection?.cancel()
        await sending?.value
    }

    /// Carries on after a sign-out that did not work.
    public func reopen() {
        isClosed = false
    }

    /// The user does not belong to the household any more.
    private func end() async {
        isClosed = true
        await cache.clear()
        onGone()
    }

    // MARK: Changes

    private func observe() {
        withObservationTracking {
            _ = store.snapshot
            _ = store.undo?.isShared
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
            guard !Task.isCancelled, let self else { return }
            if store.undo?.isShared == true {
                // Not sent yet, but a crash must not lose it.
                if store.snapshot != saved { await persist() }
            } else {
                await collectAndSend()
            }
        }
    }

    /// Queues what changed in the store and sends the queue.
    func collectAndSend() async {
        guard !isClosed else { return }
        let current = store.snapshot
        if current != known {
            unsent += current.changes(from: known)
            known = current
            revision += 1
            await persist(current)
        } else if current != saved {
            // Taken back before it was sent: the copy on the phone still has it.
            await persist(current)
        }
        await send()
    }

    /// Sending has a task of its own: a further change or a closed screen must not interrupt a
    /// request that is on its way.
    private func send() async {
        if sending == nil {
            sending = Task {
                defer { sending = nil }
                await sendQueue()
            }
        }
        await sending?.value
    }

    private func sendQueue() async {
        while !unsent.isEmpty, !isClosed {
            let batch = unsent
            do {
                try await apply(batch)
                finish(batch.count)
            } catch {
                guard error.isRefusal else { return postpone(error) }
                guard await sendAroundRefusals(batch) else { return }
            }
            await persist()
        }
    }

    /// Only a refusal is final. After anything else the queue waits for the next attempt.
    private func postpone(_ error: RepositoryError) {
        isOffline = true
    }

    /// The server refused something in the batch: everything else still has to arrive. False when
    /// sending has to stop.
    private func sendAroundRefusals(_ batch: [HouseholdChange]) async -> Bool {
        do {
            // Everything is refused to someone who no longer belongs to the household.
            guard let snapshot = try await data.snapshot() else {
                await end()
                return false
            }
            redirectTwins(in: batch, to: snapshot)
        } catch {
            postpone(error)
            return false
        }
        let refusedBefore = refusals
        guard await sendInHalves(batch[...]) else { return false }
        // Also after a redirection: the store still shows its own twin.
        guard refusals > refusedBefore || !twins.isEmpty else { return true }
        let asked = revision
        if let snapshot = try? await data.snapshot() { take(snapshot, askedAt: asked) }
        return true
    }

    /// The household has a product once per unit and a category once per name. When two phones add
    /// the same one, what the second phone recorded for it goes to the one that arrived first.
    private func redirectTwins(in batch: [HouseholdChange], to snapshot: HouseholdSnapshot) {
        for change in batch {
            switch change {
            case .saveStock(let mine) where !snapshot.stock.contains { $0.id == mine.id }:
                twins[mine.id] =
                    snapshot.stock.first { $0.name == mine.name && $0.unit == mine.unit }?.id
            case .saveCategory(let mine) where !snapshot.categories.contains { $0.id == mine.id }:
                twins[mine.id] = snapshot.categories.first { $0.name == mine.name }?.id
            default: break
            }
        }
    }

    /// Narrows a refusal down to the changes that cause it, in order and in few requests.
    private func sendInHalves(_ batch: ArraySlice<HouseholdChange>) async -> Bool {
        let middle = batch.startIndex + batch.count / 2
        for part in [batch[..<middle], batch[middle...]] where !part.isEmpty {
            do {
                if part.count == 1 {
                    try await applyAlone(part[part.startIndex])
                } else {
                    try await apply(Array(part))
                }
            } catch {
                guard error.isRefusal else {
                    postpone(error)
                    await persist()
                    return false
                }
                guard part.count == 1 else {
                    guard await sendInHalves(part) else { return false }
                    continue
                }
                failure = error
                refusals += 1
            }
            finish(part.count)
        }
        return true
    }

    private func apply(_ changes: [HouseholdChange]) async throws(RepositoryError) {
        let redirected = changes.compactMap { $0.redirecting(twins) }
        guard !redirected.isEmpty else { return }
        try await data.apply(redirected, to: store.householdID)
    }

    private func applyAlone(_ change: HouseholdChange) async throws(RepositoryError) {
        do {
            try await apply([change])
        } catch {
            guard error == .rejected else { throw error }
            for simpler in change.withFewerLinks {
                do {
                    return try await apply([simpler])
                } catch {
                    guard error == .rejected else { throw error }
                }
            }
            throw error
        }
    }

    private func finish(_ count: Int) {
        unsent.removeFirst(min(count, unsent.count))
        isOffline = false
    }

    /// Shows the server's version, unless something was changed here since it was asked for.
    private func take(_ snapshot: HouseholdSnapshot, askedAt revision: Int) {
        guard revision == self.revision, unsent.isEmpty, !isClosed, store.snapshot == known else {
            return
        }
        store.load(snapshot)
        known = store.snapshot
    }

    /// - Parameter snapshot: The store's snapshot when the caller has just built it, without
    ///   suspending since: with years of records it is not built twice for nothing.
    private func persist(_ snapshot: HouseholdSnapshot? = nil) async {
        guard !isClosed else { return }
        let current = snapshot ?? store.snapshot
        // What is not queued yet has to be sent after a restart too.
        let waiting = current == known ? unsent : unsent + current.changes(from: known)
        do {
            try await cache.save(
                CachedHousehold(snapshot: current, unsent: waiting, purchases: store.purchases),
                for: user)
            saved = current
            cannotSave = false
        } catch {
            cannotSave = true
        }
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
        guard await sendPending() else {
            failure = .offline
            return
        }
        do {
            try await households.leave()
            await end()
        } catch {
            failure = error
        }
    }

    /// Everything the member can see, straight from the server: the store may still show what was
    /// cached, and never holds the expenses too old for the snapshot.
    func completeSnapshot() async throws(RepositoryError) -> HouseholdSnapshot {
        guard await sendPending(), !isClosed else { throw .offline }
        guard var snapshot = try await data.snapshot() else { throw .forbidden }
        snapshot.expenses = try await data.allExpenses()
        return snapshot
    }

    struct Restored: Equatable {
        let records: Int
        /// The connection was lost on the way; the queue sends the rest later.
        let isWaiting: Bool
    }

    /// Adds what the household is missing from a backup.
    ///
    /// Compares with everything on the server, not with the store: that holds only recent expenses,
    /// and the older ones would look missing and be written over.
    func restore(_ backup: HouseholdSnapshot) async throws(RepositoryError) -> Restored {
        let complete = try await completeSnapshot()
        let restored = complete.restoring(backup)
        let changes = restored.changes(from: complete)
        guard !changes.isEmpty else { return Restored(records: 0, isWaiting: false) }
        let refusedBefore = refusals
        // From here on the queue takes care of it, also after a lost connection or a restart.
        unsent += changes
        revision += 1
        await persist()
        await send()
        let isWaiting = !unsent.isEmpty
        await refresh()
        let refused = refusals - refusedBefore
        return Restored(
            records: max(0, restored.recordCount - complete.recordCount - refused),
            isWaiting: isWaiting)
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

extension RepositoryError {
    /// The server understood the change and will not take it, however often it is sent.
    fileprivate var isRefusal: Bool { self == .rejected || self == .forbidden }
}
