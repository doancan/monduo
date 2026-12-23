import Core
import Foundation
import Observation

/// The member's own copies of the household: made on request or once a day, and put back from here.
@Observable
final class BackupModel {
    enum Action: Equatable {
        case save
        case restore(BackupFile)
        case delete(BackupFile)
    }

    enum Outcome: Equatable {
        case saved, deleted
        /// How many records came back; zero when the household already had everything.
        case restored(Int)
        /// The connection was lost: this many records are sent later.
        case waiting(Int)
    }

    struct Failure: Equatable {
        let action: Action
        let error: BackupError

        /// The same file will not become readable by trying again.
        var canRetry: Bool { error != .unreadable && error != .newerVersion }
    }

    /// `nil` until iCloud has answered.
    private(set) var files: [BackupFile]?
    /// Why the list could not be read.
    private(set) var listError: BackupError?
    private(set) var running: Action?
    private(set) var outcome: Outcome?
    /// Stays until something else is done, so that a failed daily backup is seen.
    private(set) var failure: Failure?

    /// Makes a copy once a day when the app is opened.
    var isAutomatic: Bool {
        didSet { defaults.set(isAutomatic, forKey: Self.automaticKey) }
    }

    /// Older copies of this household are removed.
    static let keptFiles = 10
    private static let automaticKey = "backup.automatic"

    @ObservationIgnored private let session: HouseholdSession
    @ObservationIgnored private let storage: any BackupStorage
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let today: () -> CalendarDay

    init(
        session: HouseholdSession, storage: any BackupStorage, defaults: UserDefaults = .standard,
        today: @escaping () -> CalendarDay = { CalendarDay(.now) }
    ) {
        self.session = session
        self.storage = storage
        self.defaults = defaults
        self.today = today
        isAutomatic = defaults.bool(forKey: Self.automaticKey)
    }

    func load() async {
        do {
            files = try await storage.files()
            listError = nil
        } catch {
            listError = error
        }
    }

    func backUp() async { await perform(.save) }

    /// Runs when the app is opened. A problem shows in the settings, and the next opening tries
    /// again.
    func backUpIfDue() async {
        guard isAutomatic, running == nil else { return }
        let name = name.text(on: today())
        do {
            guard try await !storage.files().contains(where: { $0.name == name }) else { return }
        } catch {
            failure = Failure(action: .save, error: error)
            return
        }
        await backUp()
        outcome = nil
    }

    func restore(_ file: BackupFile) async { await perform(.restore(file)) }

    func delete(_ file: BackupFile) async { await perform(.delete(file)) }

    func retry() async {
        if let failure { await perform(failure.action) }
    }

    /// Restoring it adds the records of a home the member was in before.
    func isFromAnotherHome(_ file: BackupFile) -> Bool { !name.matches(file) }

    private var name: BackupName { BackupName(household: session.householdID) }

    private func save() async throws(BackupError) {
        let snapshot: HouseholdSnapshot
        do throws(RepositoryError) {
            snapshot = try await session.completeSnapshot()
        } catch {
            throw error == .offline ? .offline : .failed
        }
        try await storage.save(
            HouseholdBackup(snapshot).encoded(), as: name.text(on: today()))
        let all = try await storage.files()
        files = all
        for old in all.filter(name.matches).dropFirst(Self.keptFiles) {
            try await storage.delete(old)
            files?.removeAll { $0 == old }
        }
    }

    private func putBack(_ file: BackupFile) async throws(BackupError) -> Outcome {
        let backup = try HouseholdBackup(decoding: await storage.read(file))
        do throws(RepositoryError) {
            let result = try await session.restore(backup.household)
            return result.isWaiting ? .waiting(result.records) : .restored(result.records)
        } catch {
            throw error == .offline ? .offline : .failed
        }
    }

    private func perform(_ action: Action) async {
        guard running == nil else { return }
        running = action
        defer { running = nil }
        outcome = nil
        failure = nil
        do throws(BackupError) {
            switch action {
            case .save:
                try await save()
                outcome = .saved
            case .restore(let file):
                outcome = try await putBack(file)
            case .delete(let file):
                try await storage.delete(file)
                files?.removeAll { $0 == file }
                outcome = .deleted
            }
        } catch {
            failure = Failure(action: action, error: error)
        }
    }
}
