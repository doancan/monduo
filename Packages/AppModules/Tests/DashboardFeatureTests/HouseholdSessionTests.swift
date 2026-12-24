import Core
import Foundation
import Testing

@testable import DashboardFeature

actor FakeServer: HouseholdDataRepository {
    var stored: HouseholdSnapshot?
    var error: RepositoryError?
    var refused: (@Sendable (HouseholdChange) -> Bool)?
    private(set) var received: [HouseholdChange] = []
    private(set) var attempts = 0
    var older: [ExpenseRecord] = []
    /// Holds answers back until `open()`, like a slow connection.
    private var isSlow = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ snapshot: HouseholdSnapshot?) { stored = snapshot }

    func set(_ snapshot: HouseholdSnapshot?) { stored = snapshot }
    func fail(with error: RepositoryError?) { self.error = error }
    func refuse(_ rule: @escaping @Sendable (HouseholdChange) -> Bool) { refused = rule }

    func slowDown() { isSlow = true }
    func open() {
        isSlow = false
        waiting.forEach { $0.resume() }
        waiting = []
    }
    var isWaiting: Bool { !waiting.isEmpty }
    func setOlder(_ expenses: [ExpenseRecord]) { older = expenses }

    private func answer() async throws(RepositoryError) {
        if isSlow { await withCheckedContinuation { waiting.append($0) } }
        // What a cancelled request of the real client ends in.
        if Task.isCancelled { throw .unexpected }
        if let error { throw error }
    }

    func snapshot() async throws(RepositoryError) -> HouseholdSnapshot? {
        let asked = stored
        try await answer()
        return asked
    }

    func allExpenses() async throws(RepositoryError) -> [ExpenseRecord] {
        try await answer()
        return older
    }

    func apply(
        _ changes: [HouseholdChange], to household: UUID
    ) async throws(RepositoryError) {
        attempts += 1
        try await answer()
        if let refused, changes.contains(where: refused) { throw .rejected }
        received += changes
    }
}

actor MemoryCache: HouseholdCache {
    private(set) var household: CachedHousehold?

    func load(for user: UserID) -> CachedHousehold? { household }
    private var failsToSave = false

    func failSaving(_ fails: Bool) { failsToSave = fails }
    func save(_ household: CachedHousehold, for user: UserID) throws {
        if failsToSave { throw CocoaError(.fileWriteOutOfSpace) }
        self.household = household
    }
    func clear() { household = nil }
}

struct FakeFamily: HouseholdRepository {
    func currentHousehold() async throws(RepositoryError) -> Household? { nil }
    func createHousehold(named name: HouseholdName) async throws(RepositoryError) -> Household {
        throw .unexpected
    }
    func setMemberName(_ name: MemberName) async throws(RepositoryError) {}
    func join(code: String, memberName: MemberName?) async throws(RepositoryError) -> Bool { true }
    func createInvite() async throws(RepositoryError) -> HouseholdInvite { throw .forbidden }
    func leave() async throws(RepositoryError) {}
    func removeMember(_ member: UserID) async throws(RepositoryError) {}
    func setRole(_ role: HouseholdRole, of member: UserID) async throws(RepositoryError) {}
}

@MainActor
@Suite("Household session", .timeLimit(.minutes(1)))
struct HouseholdSessionTests {
    static let me = UUID()
    static let partner = UUID()
    static let market = UUID()

    static func household(
        _ edit: (inout HouseholdSnapshot) -> Void = { _ in }
    ) -> HouseholdSnapshot {
        var snapshot = HouseholdSnapshot(
            me: me, household: .init(id: UUID(), name: "Ev"),
            members: [
                .init(userId: partner, role: .owner, displayName: "Can"),
                .init(userId: me, role: .member, displayName: "Elif"),
            ],
            settings: BudgetSettings(
                monthlyBudgetKurus: 0, cashKurus: 0, bufferKurus: 100_000, method: "payday",
                splitRule: "equal"),
            categories: [
                CategoryRecord(
                    id: market, name: "Market", symbol: "cart", color: "#298C6B", limitKurus: 0)
            ])
        edit(&snapshot)
        return snapshot
    }

    let server = FakeServer(household())
    let cache = MemoryCache()

    func makeSession(
        _ cached: CachedHousehold? = nil, onGone: @escaping () -> Void = {}
    ) -> HouseholdSession {
        HouseholdSession(
            user: UserID(Self.me),
            household: cached ?? CachedHousehold(snapshot: Self.household(), unsent: []),
            data: server, households: FakeFamily(), cache: cache, settleTime: .zero, onGone: onGone)
    }

    @Test func theSignedInMemberComesFirst() {
        let store = makeSession().store
        #expect(store.me.name == "Elif")
        #expect(store.members.map(\.name) == ["Elif", "Can"])
        // Sent back in the original order, or every member would get another colour.
        #expect(store.snapshot.members.map(\.displayName) == ["Can", "Elif"])
    }

    /// Every record with a day, loaded where the day begins earliest: anywhere else, that midnight
    /// still belongs to the day before.
    @Test func travellingToAnotherTimeZoneMovesNoRecord() async throws {
        func calendar(_ zone: String) throws -> Calendar {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(identifier: zone))
            return calendar
        }
        let day = try #require(CalendarDay(text: "2026-12-01"))
        let session = makeSession()
        session.store.load(
            Self.household {
                $0.belongings = [
                    BelongingRecord(
                        id: UUID(), name: "Ütü", symbol: "house", room: "Ev", place: "",
                        purchasedOn: day, store: "", warrantyEndsOn: day, maintenance: "")
                ]
                $0.expenses = [
                    ExpenseRecord(
                        id: UUID(), title: "Kira", amountKurus: 100, spentOn: day,
                        visibility: .household)
                ]
                $0.installments = [
                    InstallmentRecord(
                        id: UUID(), title: "Telefon", card: "", monthlyKurus: 100, totalCount: 3,
                        startedOn: day, visibility: .household)
                ]
                $0.subscriptions = [
                    SubscriptionRecord(
                        id: UUID(), name: "Su", amountKurus: 100, day: 1, symbol: "drop",
                        startedOn: day, lastPaidOn: day)
                ]
                $0.statements = [
                    StatementRecord(id: UUID(), bank: "Banka", amountKurus: 100, dueOn: day)
                ]
                $0.goals = [
                    GoalRecord(
                        id: UUID(), name: "Tatil", symbol: "sun.max", savedKurus: 0,
                        targetKurus: 100, deadline: day)
                ]
            }, calendar: try calendar("Pacific/Kiritimati"))

        for zone in ["Pacific/Kiritimati", "Europe/Istanbul", "Europe/Berlin", "Pacific/Honolulu"] {
            let calendar = try calendar(zone)
            session.store.follow(calendar)
            let now = session.store.snapshot
            #expect(now.belongings.map(\.purchasedOn) == [day], "\(zone)")
            #expect(now.belongings.map(\.warrantyEndsOn) == [day], "\(zone)")
            #expect(now.expenses.map(\.spentOn) == [day], "\(zone)")
            #expect(now.installments.map(\.startedOn) == [day], "\(zone)")
            #expect(now.subscriptions.map(\.startedOn) == [day], "\(zone)")
            #expect(now.subscriptions.map(\.lastPaidOn) == [day], "\(zone)")
            #expect(now.statements.map(\.dueOn) == [day], "\(zone)")
            #expect(now.goals.map(\.deadline) == [day], "\(zone)")
            // The screens show the same day.
            #expect(session.store.expenses.map(\.date) == [day.date(calendar: calendar)])
        }
    }

    @Test func aPaidStatementIsKeptOnTheServer() async {
        let statement = StatementRecord(
            id: UUID(), bank: "Banka", amountKurus: 100, dueOn: CalendarDay(.now))
        let session = makeSession(
            CachedHousehold(
                snapshot: Self.household { $0.statements = [statement] }, unsent: []))

        session.store.markPaid(session.store.statements[0])
        await session.sendPending()

        #expect(session.store.statements.isEmpty)
        #expect(await server.received == [.payStatement(statement.id, on: CalendarDay(.now))])

        // The server does not return it any more; that is not a deletion.
        await session.refresh()
        #expect(await server.received.count == 1)
    }

    @Test func openingAHouseholdSendsNothing() async {
        let full = Self.household {
            $0.shopping = [
                ShoppingRecord(id: UUID(), name: "Süt", quantity: "2 litre", category: "dairy")
            ]
            $0.expenses = [
                ExpenseRecord(
                    id: UUID(), title: "Migros", categoryId: nil, amountKurus: 12_345,
                    spentOn: CalendarDay(.now), visibility: .partners, paidBy: UUID())
            ]
        }
        let session = makeSession(CachedHousehold(snapshot: full, unsent: []))
        await session.collectAndSend()
        #expect(await server.received.isEmpty)
    }

    @Test func aChangeOnTheScreenReachesTheServerByItself() async {
        let session = makeSession()
        session.store.addToList(line: "2 litre süt")
        while await server.received.isEmpty { await Task.yield() }
        guard case .addToList(let record) = await server.received.first else {
            Issue.record("Expected a new list entry")
            return
        }
        #expect(record.name == "Süt")
        #expect(record.quantity == "2 litre")
        #expect(record.category == "dairy")
    }

    @Test func changesMadeOfflineSurviveARestart() async throws {
        await server.fail(with: .offline)
        let session = makeSession()
        session.store.addToList(line: "Ekmek")
        await session.collectAndSend()
        #expect(session.isOffline)

        let cached = try #require(await cache.household)
        #expect(cached.unsent.count == 1)
        await server.fail(with: nil)
        let restarted = makeSession(cached)
        #expect(restarted.store.shopping.map(\.name) == ["Ekmek"])
        await restarted.collectAndSend()

        // The first session may still be around and repeat it; the change is the same one.
        #expect(await Set(server.received.map { "\($0)" }) == ["\(cached.unsent[0])"])
        #expect(await cache.household?.unsent.isEmpty == true)
        #expect(!restarted.isOffline)
    }

    @Test func refreshingTakesOverWhatTheOthersChanged() async {
        let session = makeSession()
        await server.set(
            Self.household {
                $0.shopping = [ShoppingRecord(id: UUID(), name: "Muz", category: "produce")]
            })
        await session.refresh()
        #expect(session.store.shopping.map(\.name) == ["Muz"])
        #expect(await server.received.isEmpty)
    }

    @Test func aRefusedChangeIsTakenBackAndTheRestArrives() async {
        let session = makeSession()
        await server.refuse {
            if case .addToList(let item) = $0 { item.name == "Kötü" } else { false }
        }
        session.store.addToList(name: "Kötü")
        session.store.addToList(name: "İyi")
        await session.collectAndSend()

        #expect(session.failure == .rejected)
        #expect(await server.received.count == 1)
        // The screen shows the server's version again.
        #expect(!session.store.shopping.contains { $0.name == "Kötü" })
    }

    @Test func editingWhileAChangeIsOnItsWayLosesNothing() async {
        let session = makeSession()
        await server.slowDown()
        for number in 1...8 {
            session.store.addToList(name: "Ürün \(number)")
            while await !server.isWaiting { await Task.yield() }
            for _ in 0..<20 { await Task.yield() }
        }
        await server.open()
        #expect(await session.sendPending())
        #expect(await server.received.count == 8)
        #expect(session.failure == nil)
    }

    @Test func aBrokenServerDoesNotCostAnyChange() async {
        let session = makeSession()
        await server.fail(with: .unexpected)
        session.store.addToList(name: "Ekmek")
        for _ in 0..<12 { await session.refresh() }
        #expect(session.isOffline)
        #expect(await cache.household?.unsent.count == 1)

        await server.fail(with: nil)
        #expect(await session.sendPending())
        #expect(await server.received.count == 1)
    }

    @Test func aLateAnswerDoesNotReplaceANewerChange() async {
        let session = makeSession()
        await server.slowDown()
        async let refreshed: Void = session.refresh()
        while await !server.isWaiting { await Task.yield() }
        session.store.addToList(name: "Ekmek")
        async let sent = session.sendPending()
        while await server.attempts == 0 { await Task.yield() }
        await server.open()
        _ = await (refreshed, sent)
        #expect(session.store.shopping.map(\.name) == ["Ekmek"])
    }

    @Test func anExpenseSurvivesItsDeletedCategory() async {
        let session = makeSession()
        await server.refuse {
            if case .saveExpense(let expense) = $0 { expense.categoryId != nil } else { false }
        }
        session.store.addExpense(title: "Migros", amount: 100, category: "Market")
        await session.collectAndSend()
        #expect(session.failure == nil)
        #expect(await server.received.count == 1)
    }

    @Test func nothingIsSavedAfterTheSessionIsClosed() async {
        let session = makeSession()
        await session.close()
        await cache.clear()
        session.store.addToList(name: "Ekmek")
        await session.collectAndSend()
        #expect(await cache.household == nil)
        #expect(await server.received.isEmpty)
    }

    @Test func leavingWaitsForUnsentChanges() async {
        var isGone = false
        let session = makeSession { isGone = true }
        await server.fail(with: .offline)
        session.store.addToList(name: "Ekmek")
        await session.leave()
        #expect(!isGone)
        #expect(session.failure == .offline)
    }

    @Test func theExportIncludesOldExpenses() async throws {
        let session = makeSession()
        await server.setOlder([
            ExpenseRecord(
                id: UUID(), title: "Eski", amountKurus: 100,
                spentOn: CalendarDay(Date(timeIntervalSince1970: 1_600_000_000)),
                visibility: .household)
        ])
        #expect(try await session.completeSnapshot().expenses.map(\.title) == ["Eski"])
    }

    @Test func leavingTheHouseholdElsewhereClosesIt() async {
        var isGone = false
        let session = makeSession { isGone = true }
        await server.set(nil)
        await session.refresh()
        #expect(isGone)
        #expect(await cache.household == nil)
    }
}

@MainActor
@Suite("Derived household numbers")
struct DerivedNumbersTests {
    func date(monthsAgo: Int) -> Date {
        Calendar.current.date(byAdding: .month, value: -monthsAgo, to: .now) ?? .now
    }

    func store(_ edit: (inout HouseholdSnapshot) -> Void) -> HouseholdStore {
        HouseholdStore(HouseholdSessionTests.household(edit))
    }

    @Test func spendingWithoutACategoryStillCounts() {
        let store = store {
            $0.expenses = [
                ExpenseRecord(
                    id: UUID(), title: "Pazar", amountKurus: 5_000, spentOn: CalendarDay(.now),
                    visibility: .household)
            ]
        }
        #expect(store.categories[0].spent == 0)
        #expect(store.spentThisMonth == 50)
    }

    @Test func laterSharesOfAPurchaseCountEachMonth() {
        let store = store {
            $0.installments = [
                InstallmentRecord(
                    id: UUID(), title: "Buzdolabı", card: "",
                    categoryId: HouseholdSessionTests.market,
                    monthlyKurus: 100_000, totalCount: 3,
                    startedOn: CalendarDay(date(monthsAgo: 2)),
                    visibility: .household, paidBy: HouseholdSessionTests.me),
                InstallmentRecord(
                    id: UUID(), title: "Bitmiş", card: "", categoryId: HouseholdSessionTests.market,
                    monthlyKurus: 100_000, totalCount: 2,
                    startedOn: CalendarDay(date(monthsAgo: 2)),
                    visibility: .household),
            ]
        }
        #expect(store.categories[0].spent == 1_000)
        #expect(store.activeInstallments.map(\.title) == ["Buzdolabı"])
        #expect(store.activeInstallments[0].paidCount == 3)
        // Both had a share last month.
        #expect(store.lastMonthSpent == 2_000)
        #expect(store.settlements.first?.amount == 500)
    }

    @Test func onlyThisMonthIsSettled() {
        let store = store {
            $0.expenses = [
                ExpenseRecord(
                    id: UUID(), title: "Eski", amountKurus: 100_000,
                    spentOn: CalendarDay(date(monthsAgo: 1)), visibility: .household,
                    paidBy: HouseholdSessionTests.partner)
            ]
        }
        #expect(store.settlements.isEmpty)
        #expect(store.lastMonthSpent == 1_000)
    }

    @Test func aPaidBillMovesToTheNextMonth() throws {
        let store = store {
            $0.subscriptions = [
                SubscriptionRecord(
                    id: UUID(), name: "İnternet", amountKurus: 44_900, day: 15, symbol: "wifi",
                    startedOn: CalendarDay(.now))
            ]
        }
        let due = store.subscriptions[0].due(on: .now)
        store.markPaid(store.subscriptions[0])
        #expect(
            store.subscriptions[0].nextRenewal(on: .now) > due.addingTimeInterval(60 * 60 * 24 * 20)
        )
        #expect(store.spentThisMonth == 449)
    }

    @Test func deletingAPurchaseEndsItsPlan() {
        let store = store { _ in }
        store.addInstallmentPurchase(
            title: "Mikser", total: 900, count: 3, card: "", category: "Market",
            visibility: .household, paidBy: nil, date: .now)
        store.delete(store.expenses[0])
        #expect(store.installments.isEmpty)
        #expect(store.spentThisMonth == 0)
    }

    @Test func renamingACategoryTakesItsSpendingAlong() {
        let store = store { _ in }
        store.addExpense(title: "Migros", amount: 100, category: "Market")
        store.update(
            store.categories[0], name: "Mutfak", symbol: "cart", color: .red, limit: 500)
        #expect(store.expenses[0].category == "Mutfak")
        #expect(store.categories[0].spent == 100)
    }

    @Test(arguments: [
        ("Süt", "Süt ve kahvaltı"), ("Zeytinyağı", "Temel gıda"), ("Sabun", "Diğer"),
        ("Ekmek", "Fırın"), ("Domates", "Manav"), ("Çamaşır deterjanı", "Temizlik"),
        ("Su", "Temel gıda"),
    ])
    func productsFindTheirAisle(name: String, aisle: String) {
        #expect(Aisle.guess(name).title == aisle)
    }

    @Test(arguments: [
        ("2 litre süt", "2 litre", "Süt"), ("3 ekmek", "3", "Ekmek"), ("yumurta", "", "Yumurta"),
        ("1,5 kg kıyma", "1,5 kg", "Kıyma"), ("7 up", "7", "Up"),
    ])
    func aTypedLineIsSplit(line: String, quantity: String, name: String) {
        let split = HouseholdStore.split(line)
        #expect(split.quantity == quantity)
        #expect(split.name == name)
    }

    @Test func moneyAndColoursSurviveTheRoundTrip() {
        #expect(Decimal(kurus: 33_334).kurus == 33_334)
        #expect(Decimal(-0.5).kurus == -50)
        #expect(
            BudgetCategory(name: "", symbol: "", color: .init(hex: "#298C6B"), spent: 0, limit: 0)
                .color.hex == "#298C6B")
        #expect("  \(String(repeating: "a", count: 50)) ".fitted(40).count == 40)
    }
}

@MainActor
@Suite("Reminders and export")
struct RemindersAndExportTests {
    @Test func paymentsAreAnnouncedTheDayBefore() throws {
        let calendar = Calendar.current
        let now = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 12)))
        func due(_ day: Int) throws -> UpcomingPayment {
            UpcomingPayment(
                title: "Netflix", amount: 230,
                due: try #require(
                    calendar.date(from: DateComponents(year: 2026, month: 3, day: day))),
                symbol: "play.tv")
        }
        let plans = PaymentReminders.plans(
            payments: [try due(15), try due(11)], reminders: [], now: now)
        // The one for tomorrow would have been this morning.
        #expect(plans.count == 1)
        #expect(plans[0].date.day == 14)
        #expect(plans[0].date.hour == 10)
        #expect(!plans[0].body.contains("230"))
    }

    @Test func theExportHoldsEverythingTheMemberSees() throws {
        let store = HouseholdStore(HouseholdSessionTests.household())
        store.addToList(line: "Ekmek")
        let text = try #require(
            String(data: HouseholdBackup(store.snapshot).encoded(), encoding: .utf8))
        #expect(text.contains("Ekmek"))
        #expect(text.contains("Market"))
    }
}

@MainActor
@Suite("Daily allowance")
struct DailyAllowanceTests {
    @Test func theBudgetDecidesUntilABalanceIsEntered() {
        let store = HouseholdStore(HouseholdSessionTests.household())
        store.monthlyBudget = Decimal(store.daysLeftInMonth * 100)
        #expect(store.dailyAllowance == 100)

        store.addAccount(name: "Vadesiz", kind: .bank, balance: 50_000, isPersonal: false)
        #expect(store.dailyAllowance == store.safeToSpend.perDay)
    }

    @Test func anOverspentBudgetLeavesNothing() {
        let store = HouseholdStore(HouseholdSessionTests.household())
        store.monthlyBudget = 100
        store.addExpense(title: "Market", amount: 250, category: "Market")
        #expect(store.dailyAllowance == 0)
    }
}

@MainActor
@Suite("Bills")
struct BillTests {
    @Test func aBillIsDueOnItsDayAndMovesOnOncePaid() throws {
        let calendar = Calendar.current
        func date(_ month: Int, _ day: Int) throws -> Date {
            try #require(
                calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12)))
        }
        var bill = Subscription(name: "Elektrik", amount: 900, day: 23, symbol: "bolt")
        let today = try date(9, 23)
        #expect(bill.nextRenewal(on: today) == calendar.startOfDay(for: today))
        bill.lastPaid = bill.nextRenewal(on: today)
        #expect(bill.nextRenewal(on: today) == calendar.startOfDay(for: try date(10, 23)))
        #expect(
            bill.nextRenewal(on: try date(10, 1)) == calendar.startOfDay(for: try date(10, 23)))
    }

    @Test func aLatePaymentDoesNotSkipTheNextBill() throws {
        let calendar = Calendar.current
        func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: year, month: month, day: day)))
        }
        // Due on Tuesday 22 December, paid a day later.
        let today = try date(2026, 12, 23)
        var bill = Subscription(name: "Elektrik", amount: 900, day: 22, symbol: "bolt")
        #expect(bill.due(on: today) == (try date(2026, 12, 22)))
        bill.lastPaid = bill.due(on: today)
        #expect(bill.nextRenewal(on: today) == (try date(2027, 1, 22)))
        #expect(!bill.canBePaid(on: today))

        // Paid two days early: the same bill can not be paid again.
        var early = Subscription(name: "İnternet", amount: 449, day: 25, symbol: "wifi")
        early.lastPaid = early.due(on: today)
        #expect(early.lastPaid == (try date(2026, 12, 25)))
        #expect(early.nextRenewal(on: today) == (try date(2027, 1, 25)))
        #expect(!early.canBePaid(on: today))
        early.lastPaid = try date(2027, 1, 25)
        #expect(early.nextRenewal(on: today) == (try date(2027, 2, 25)))
    }

    @Test func anUnpaidBillStaysUntilTheNextOneIsCloser() throws {
        let calendar = Calendar.current
        func date(_ month: Int, _ day: Int) throws -> Date {
            try #require(
                calendar.date(from: DateComponents(year: 2026, month: month, day: day)))
        }
        // Due on Tuesday 10 November.
        var bill = Subscription(
            name: "Elektrik", amount: 900, day: 10, symbol: "bolt", since: try date(9, 1))
        #expect(bill.due(on: try date(11, 9)) == (try date(11, 10)))
        #expect(bill.due(on: try date(11, 12)) == (try date(11, 10)))
        #expect(bill.isOverdue(on: try date(11, 12)))
        #expect(!bill.isOverdue(on: try date(11, 10)))
        #expect(bill.due(on: try date(11, 28)) == (try date(12, 10)))

        bill.lastPaid = try date(11, 10)
        #expect(bill.due(on: try date(11, 12)) == (try date(12, 10)))

        // Added after its day of this month: nothing was missed.
        let new = Subscription(
            name: "Su", amount: 90, day: 10, symbol: "drop", since: try date(11, 12))
        #expect(new.due(on: try date(11, 12)) == (try date(12, 10)))
        #expect(!new.isOverdue(on: try date(11, 12)))
    }

    @Test func aBillOnAWeekendKeepsItsDay() throws {
        let calendar = Calendar.current
        func date(_ day: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: day)))
        }
        // 12 December 2026 is a Saturday; only paydays move to the Friday before.
        let bill = Subscription(
            name: "iCloud+", amount: 80, day: 12, symbol: "icloud", since: try date(1))
        #expect(bill.due(on: try date(11)) == (try date(12)))
        #expect(!bill.isOverdue(on: try date(12)))
        #expect(bill.isOverdue(on: try date(13)))
        #expect(HouseholdStore.nextOccurrence(of: 12, after: try date(1)) == (try date(11)))
    }

    @Test func statementsAndBillsArePaidFromOneList() throws {
        let store = HouseholdStore(HouseholdSessionTests.household())
        store.addAccount(name: "Vadesiz", kind: .bank, balance: 10_000, isPersonal: false)
        let calendar = Calendar.current
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: .now))
        let later = try #require(calendar.date(byAdding: .day, value: 20, to: .now))
        store.subscriptions = [
            Subscription(
                name: "İnternet", amount: 400, day: calendar.component(.day, from: tomorrow),
                symbol: "wifi"),
            Subscription(
                name: "Netflix", amount: 200, day: calendar.component(.day, from: later),
                symbol: "play.tv", lastPaid: calendar.date(byAdding: .month, value: -1, to: later)),
        ]
        store.statements = [CardStatement(bank: "Banka", amount: 3_000, due: .now)]
        #expect(store.payments.map(\.amount) == [3_000, 400, 200])
        // Too far ahead: a second tap must not pay the next month.
        #expect(store.payments.map(store.canBePaid) == [true, true, false])

        store.markPaid(store.statements[0], from: store.accounts[0].id)
        for bill in store.subscriptions { store.markPaid(bill, from: store.accounts[0].id) }
        #expect(store.statements.isEmpty)
        #expect(store.cashOnHand == 6_600)
        // Paying a card statement is not new spending.
        #expect(store.expenses.map(\.title) == ["İnternet"])
    }

    @Test func theSampleListsItsOwnBillsAndStatements() {
        let store = HouseholdStore.sample()
        let known = Set(store.subscriptions.map(\.id) + store.statements.map(\.id))
        #expect(!store.payments.isEmpty)
        #expect(store.payments.allSatisfy { known.contains($0.id) })
    }

    @Test func payingABillAddedAfterItsDayPaysTheOneShown() throws {
        let store = HouseholdStore(HouseholdSessionTests.household())
        let calendar = Calendar.current
        let recently = try #require(calendar.date(byAdding: .day, value: -3, to: .now))
        store.subscriptions = [
            Subscription(
                name: "Su", amount: 90, day: calendar.component(.day, from: recently),
                symbol: "drop", since: .now)
        ]
        let shown = store.subscriptions[0].due(on: .now)
        #expect(shown > .now)
        store.markPaid(store.subscriptions[0])
        #expect(store.subscriptions[0].due(on: .now) > shown)
        store.markPaid(store.subscriptions[0])
        #expect(store.expenses.filter { $0.title == "Su" }.count == 1)
    }

    @Test func anOverdueBillIsStillTakenOffWhatIsSafeToSpend() throws {
        let store = HouseholdStore(HouseholdSessionTests.household())
        store.safetyBuffer = 0
        store.addAccount(name: "Vadesiz", kind: .bank, balance: 10_000, isPersonal: false)
        let calendar = Calendar.current
        let recently = try #require(calendar.date(byAdding: .day, value: -3, to: .now))
        store.subscriptions = [
            Subscription(
                name: "Elektrik", amount: 900, day: calendar.component(.day, from: recently),
                symbol: "bolt")
        ]
        #expect(store.payments.map(\.title) == ["Elektrik"])
        let overdue = try #require(store.payments.first)
        #expect(overdue.isOverdue(on: .now))
        #expect(store.upcoming.map(\.detail) == [String(localized: "Gecikti")])
        // The next one is still announced.
        #expect(PaymentReminders.plans(payments: [overdue], reminders: []).count == 1)
        #expect(store.safeToSpend.available == 9_100)
        store.markPaid(store.subscriptions[0], from: store.accounts[0].id)
        #expect(store.cashOnHand == 9_100)
    }

    @Test func payingABillTakesTheMoneyFromTheAccount() {
        let store = HouseholdStore(HouseholdSessionTests.household())
        store.addAccount(name: "Vadesiz", kind: .bank, balance: 10_000, isPersonal: false)
        let account = store.accounts[0].id
        store.save(
            Subscription(name: "Netflix", amount: 230, day: 12, symbol: "play.tv"),
            in: \.subscriptions)
        store.markPaid(store.subscriptions[0], from: account)
        store.markPaid(store.subscriptions[0], from: account)
        #expect(store.cashOnHand == 9_770)
        #expect(store.expenses.count == 1)
        store.undoLast()
        #expect(store.cashOnHand == 10_000)
    }

    @Test func payingAStatementWithoutABalanceKeepsTheBudgetAllowance() {
        let store = HouseholdStore(HouseholdSessionTests.household())
        store.monthlyBudget = 30_000
        store.save(CardStatement(bank: "Banka", amount: 5_000, due: .now), in: \.statements)
        let allowance = store.dailyAllowance
        store.markPaid(store.statements[0])
        #expect(!store.tracksCash)
        #expect(store.dailyAllowance == allowance)
    }

    @Test func undoingAPaymentMakesTheBillDueAgain() {
        let store = HouseholdStore(HouseholdSessionTests.household())
        store.save(
            Subscription(name: "Netflix", amount: 230, day: 12, symbol: "play.tv"),
            in: \.subscriptions)
        let due = store.subscriptions[0].nextRenewal(on: .now)
        store.markPaid(store.subscriptions[0])
        store.undoLast()
        #expect(store.subscriptions[0].nextRenewal(on: .now) == due)
        #expect(store.expenses.isEmpty)
    }
}
