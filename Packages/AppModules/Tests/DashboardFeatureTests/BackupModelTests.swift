import Core
import Foundation
import Testing

@testable import DashboardFeature

actor MemoryBackups: BackupStorage {
    private(set) var contents: [String: Data] = [:]
    var error: BackupError?

    func fail(with error: BackupError?) { self.error = error }

    func files() async throws(BackupError) -> [BackupFile] {
        if let error { throw error }
        return contents.keys.sorted(by: >).map { BackupFile(name: $0, savedAt: .now) }
    }
    func save(_ data: Data, as name: String) async throws(BackupError) {
        if let error { throw error }
        contents[name] = data
    }
    func read(_ file: BackupFile) async throws(BackupError) -> Data {
        guard let data = contents[file.name] else { throw .failed }
        return data
    }
    func delete(_ file: BackupFile) async throws(BackupError) { contents[file.name] = nil }
}

@MainActor
@Suite("Backups", .timeLimit(.minutes(1)))
struct BackupModelTests {
    static let home = HouseholdSessionTests.household()
    let server = FakeServer(home)
    let storage = MemoryBackups()
    let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
    }

    func makeModel(day: String = "2026-12-23") -> BackupModel {
        let session = HouseholdSession(
            user: UserID(HouseholdSessionTests.me),
            household: CachedHousehold(snapshot: Self.home, unsent: []), data: server,
            households: FakeFamily(), cache: MemoryCache(), settleTime: .zero, onGone: {})
        return BackupModel(session: session, storage: storage, defaults: defaults) {
            CalendarDay(text: day) ?? CalendarDay(.now)
        }
    }

    static func expense(_ title: String) -> ExpenseRecord {
        ExpenseRecord(
            id: UUID(), title: title, categoryId: nil, amountKurus: 100,
            spentOn: CalendarDay(.now), visibility: .household, paidBy: nil)
    }

    func store(_ snapshot: HouseholdSnapshot) async throws -> BackupFile {
        try await storage.save(HouseholdBackup(snapshot).encoded(), as: "Monduo-old.json")
        return BackupFile(name: "Monduo-old.json", savedAt: .now)
    }

    @Test func aBackupHoldsExpensesTheStoreDoesNotHave() async throws {
        await server.setOlder([Self.expense("Eski")])
        let model = makeModel()
        await model.backUp()
        #expect(model.outcome == .saved)
        let data = try #require(await storage.contents.values.first)
        #expect(try HouseholdBackup(decoding: data).household.expenses.map(\.title) == ["Eski"])
    }

    /// The store knows only recent expenses; the older ones must not be written over.
    @Test func restoringSendsOnlyWhatTheServerLacks() async throws {
        let old = Self.expense("Eski")
        let lost = Self.expense("Silinen")
        await server.setOlder([old])
        var backup = Self.home
        var outdated = old
        outdated.title = "Eski (önceki hali)"
        backup.expenses = [outdated, lost]

        let model = makeModel()
        await model.restore(try await store(backup))

        #expect(model.outcome == .restored(1))
        #expect(await server.received == [.saveExpense(lost)])
    }

    @Test func restoringNeedsAConnection() async throws {
        let file = try await store(Self.home)
        await server.fail(with: .offline)
        let model = makeModel()
        await model.restore(file)
        #expect(model.failure?.error == .offline)
    }

    @Test func aFileOfALaterVersionIsRefused() async throws {
        try await storage.save(Data(#"{"version": 99}"#.utf8), as: "Monduo-new.json")
        let model = makeModel()
        await model.restore(BackupFile(name: "Monduo-new.json", savedAt: .now))
        #expect(model.failure?.error == .newerVersion)
        #expect(model.failure?.canRetry == false)
        #expect(await server.received.isEmpty)
    }

    @Test func theDailyBackupRunsOnceADayAndOnlyWhenWanted() async {
        await makeModel().backUpIfDue()
        #expect(await storage.contents.isEmpty)

        makeModel().isAutomatic = true
        await makeModel().backUpIfDue()
        await makeModel().backUpIfDue()
        #expect(await storage.contents.count == 1)
        await makeModel(day: "2026-12-24").backUpIfDue()
        #expect(await storage.contents.count == 2)
    }

    @Test func oldCopiesOfThisHomeGoButAnotherHomesStay() async throws {
        let other = BackupName(household: UUID()).text(
            on: try #require(CalendarDay(text: "2020-01-01")))
        try await storage.save(Data(), as: other)
        for day in 10...22 { await makeModel(day: "2026-12-\(day)").backUp() }
        let names = await storage.contents.keys
        #expect(names.count == BackupModel.keptFiles + 1)
        #expect(names.contains(other))
    }

    @Test func missingICloudIsReported() async {
        await storage.fail(with: .unavailable)
        let model = makeModel()
        await model.load()
        #expect(model.listError == .unavailable)
        #expect(model.files == nil)
    }

    @Test func aFailedDailyBackupStaysVisibleUntilItIsRepeated() async {
        let model = makeModel()
        model.isAutomatic = true
        await storage.fail(with: .failed)
        await model.backUpIfDue()
        await storage.fail(with: nil)
        await model.load()
        #expect(model.failure?.action == .save)
        await model.retry()
        #expect(model.failure == nil)
        #expect(model.outcome == .saved)
    }

    @Test func refusedRecordsAreNotCountedAsRestored() async throws {
        let lost = Self.expense("Silinen")
        var backup = Self.home
        backup.expenses = [lost, Self.expense("Kira")]
        await server.refuse { change in
            if case .saveExpense(let record) = change { record.id == lost.id } else { false }
        }
        let model = makeModel()
        await model.restore(try await store(backup))
        #expect(model.outcome == .restored(1))
    }

    @Test func aBackupHoldsWhatOthersAddedSinceTheAppWasLastOpen() async throws {
        var newer = Self.home
        newer.goals = [
            GoalRecord(
                id: UUID(), name: "Tatil", symbol: "airplane", savedKurus: 0, targetKurus: 100,
                deadline: CalendarDay(.now))
        ]
        await server.set(newer)
        await makeModel().backUp()
        let data = try #require(await storage.contents.values.first)
        #expect(try HouseholdBackup(decoding: data).household.goals.map(\.name) == ["Tatil"])
    }
}
