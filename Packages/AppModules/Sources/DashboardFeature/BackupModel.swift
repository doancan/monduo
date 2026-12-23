import Core
import Foundation
import Observation

/// The member's own copies of the household: made on request or once a day, and put back from here.
@Observable
final class BackupModel {
    enum Activity: Equatable {
        case saving, restoring, deleting
    }

    enum Outcome: Equatable {
        case saved
        /// How many records came back; zero when the household already had everything.
        case restored(Int)
    }

    /// `nil` until iCloud has answered.
    private(set) var files: [BackupFile]?
    private(set) var activity: Activity?
    private(set) var outcome: Outcome?
    private(set) var error: BackupError?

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
            error = nil
        } catch {
            self.error = error
        }
    }

    func backUp() async {
        await perform(.saving) { () async throws(BackupError) in
            try await save()
            return .saved
        }
    }

    /// Runs when the app is opened. Quiet: a problem shows in the settings, and the next opening
    /// tries again.
    func backUpIfDue() async {
        guard isAutomatic, activity == nil else { return }
        let name = name.text(on: today())
        do {
            guard try await !storage.files().contains(where: { $0.name == name }) else { return }
        } catch {
            self.error = error
            return
        }
        await backUp()
        outcome = nil
    }

    func restore(_ file: BackupFile) async {
        await perform(.restoring) { () async throws(BackupError) in
            let backup = try HouseholdBackup(decoding: await storage.read(file))
            do throws(RepositoryError) {
                return .restored(try await session.restore(backup.household))
            } catch {
                throw error == .offline ? .offline : .failed
            }
        }
    }

    func delete(_ file: BackupFile) async {
        await perform(.deleting) { () async throws(BackupError) in
            try await storage.delete(file)
            files?.removeAll { $0 == file }
            return nil
        }
    }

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

    private func perform(
        _ activity: Activity, _ work: () async throws(BackupError) -> Outcome?
    ) async {
        guard self.activity == nil else { return }
        self.activity = activity
        defer { self.activity = nil }
        outcome = nil
        error = nil
        do { outcome = try await work() } catch { self.error = error }
    }
}
