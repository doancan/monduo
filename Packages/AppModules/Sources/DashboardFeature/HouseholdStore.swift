import Core
import Observation
import SwiftUI

/// The household's data and the rules on top of it, shared by every tab. It knows nothing about the
/// server: `HouseholdSession` fills it and sends what changes.
@Observable
final class HouseholdStore {
    var householdID = UUID() {
        didSet { isSetupCardDismissed = Self.isSetupCardDismissed(for: householdID) }
    }
    /// The first-run card on Today, closed for good by someone who lives alone.
    private(set) var isSetupCardDismissed = false
    var householdName: String
    /// True for made-up data, which the app labels as such.
    var isSample = false
    var showsSampleNotice = false
    var members: [Member]
    /// The signed-in member; listed first.
    var me: Member { members.first ?? .former }

    var shopping: [ShoppingEntry] = [] { didSet { recalculate() } }
    var stock: [StockItem] = []
    var belongings: [Belonging] = [] { didSet { recalculate() } }
    var expenses: [Expense] = [] { didSet { recalculate() } }
    var categories: [BudgetCategory] = []
    var payments: [UpcomingPayment] = []
    var reminders: [Reminder] = []
    var installments: [Installment] = [] { didSet { recalculate() } }
    var subscriptions: [Subscription] = [] { didSet { recalculate() } }
    var statements: [CardStatement] = [] { didSet { recalculate() } }
    /// Paid on this phone and not yet dropped by the server, which keeps them as history.
    var paidStatements: [StatementRecord] = []
    /// The calendar whose midnights the dates of the records are. Turning them back into days with
    /// another time zone would move them to the day before or after.
    @ObservationIgnored var dayCalendar = CalendarDay.calendar
    var goals: [SavingsGoal] = []
    /// While a whole snapshot is being put in place; derived numbers follow once at the end.
    var isLoading = false
    static let limitWarningRatio = 0.8
    var incomes: [IncomeSource] = []
    var accounts: [Account] = []
    var transfers: [AccountTransfer] = [] { didSet { recalculate() } }
    /// Money members paid each other to even out; see `balances`.
    var settlementPayments: [SettlementPayment] = []
    /// The total entered in version 1.0, shown until the server has turned it into an account.
    var cashFromFirstVersion: Decimal = 0
    /// Kept aside so "safe to spend" never reaches zero exactly on payday.
    var safetyBuffer: Decimal = 1_000
    var budgetMethod = BudgetMethod.payday
    var splitRule = SplitRule.equal
    var quickAmounts: [Decimal] = [120, 250, 500, 1_000]
    /// The signed-in member's notification choices (FR-071).
    var notifyOnPartnerExpense = true
    var notifyOnLimit = true
    var notifyOnPaymentDue = true
    var notifyOnChildExpense = false
    var lastMonthSpent: Decimal = 0
    /// Spending in the same days of last month, for an honest comparison.
    var lastMonthSamePeriodSpent: Decimal = 0
    /// Total spending per month, oldest first; the last entry is the current month.
    var monthlyHistory: [(month: String, amount: Double)] = []

    var monthlyBudget: Decimal = 0
    var monthlyIncome: Decimal { incomes.reduce(0) { $0 + $1.amount } }

    /// Hides money amounts: useful on a phone the family shares. Kept on this phone.
    var hidesAmounts = UserDefaults.standard.bool(forKey: hidesAmountsKey) {
        didSet { UserDefaults.standard.set(hidesAmounts, forKey: Self.hidesAmountsKey) }
    }
    private static let hidesAmountsKey = "settings.hidesAmounts"
    /// The quick-add sheet, opened from the trailing + of any tab.
    var isQuickAddPresented = false
    private(set) var quickAddKind = QuickAddKind.expense

    func quickAdd(_ kind: QuickAddKind) {
        quickAddKind = kind
        isQuickAddPresented = true
    }
    var hasInvitedFamily: Bool { members.count > 1 }
    /// "Eşimle" needs to know who the adults are, which the server does not store yet.
    var visibilities: [Visibility] {
        isSample ? Visibility.allCases : [.household, .personal]
    }
    /// A few words that are sure to find something, besides the recent ones listed above them.
    var searchSuggestions: [String] {
        let words =
            isSample
            ? ["HDMI kablo", "Garanti", "Pil", "Fatura"]
            : belongings.prefix(2).map(\.name) + stock.prefix(2).map(\.name)
                + expenses.prefix(2).map(\.title)
        let recent = Set(recentSearches.map(\.searchKey))
        return Array(words.uniqued().filter { !recent.contains($0.searchKey) }.prefix(5))
    }
    /// Things this household buys again and again.
    var usuals: [String] {
        purchases.sorted { ($0.count, $0.lastBought) > ($1.count, $1.lastBought) }
            .prefix(8).map(\.name)
    }
    var purchases: [Purchase] = []
    var recentSearches: [String] = []
    /// A household that has just been created: no list, stock or spending yet.
    var isFresh: Bool { shopping.isEmpty && stock.isEmpty && expenses.isEmpty && !hasBudget }
    var hasBudget: Bool { monthlyBudget > 0 || tracksCash || !incomes.isEmpty }

    enum SetupStep: CaseIterable { case invite, list, budget }

    func isDone(_ step: SetupStep) -> Bool {
        switch step {
        case .invite: hasInvitedFamily
        case .list: !shopping.isEmpty || !stock.isEmpty
        case .budget: monthlyBudget > 0
        }
    }

    /// By title or category. A year holds thousands of records but few different words, so each
    /// word is compared once: this runs on every keystroke.
    func expenses(matching query: String) -> [Expense] {
        let key = query.searchKey
        guard !key.isEmpty else { return expenses }
        var titles: [String: Bool] = [:]
        var categories: [String: Bool] = [:]
        func remembered(
            _ word: String, in answers: inout [String: Bool], matches: (String) -> Bool
        ) -> Bool {
            if let answer = answers[word] { return answer }
            let answer = matches(word)
            answers[word] = answer
            return answer
        }
        return expenses.filter { expense in
            remembered(expense.title, in: &titles) { $0.searchKey.contains(key) }
                || remembered(expense.category, in: &categories) {
                    $0.searchKey.contains(key)
                        || $0.localizedIfBuiltIn.searchKey.contains(key)
                }
        }
    }

    /// Found by the bank, and all of them by the word for a statement.
    func statements(matching query: String) -> [CardStatement] {
        let key = query.searchKey
        let words = ["ekstreler", String(localized: "Ekstreler")]
        // A letter or two are not that word yet.
        if key.count > 2, words.contains(where: { $0.searchKey.hasPrefix(key) }) {
            return statements
        }
        return statements.filter { $0.bank.searchKey.contains(key) }
    }

    /// The category this merchant was last filed under.
    func usualCategory(for merchant: String) -> String? {
        let key = merchant.trimmingCharacters(in: .whitespaces).searchKey
        guard !key.isEmpty else { return nil }
        var others = Set<String>()
        let last = expenses.first { expense in
            guard !others.contains(expense.title) else { return false }
            if expense.title.searchKey == key { return true }
            others.insert(expense.title)
            return false
        }?.category
        return categories.first { $0.name == last }?.name
    }

    /// Recently used merchants for one-tap entry, newest first, without duplicates.
    var recentMerchants: [(title: String, category: String, amount: Decimal)] {
        var seen = Set<String>()
        return expenses.compactMap { expense in
            guard !seen.contains(expense.title), expense.title != expense.category,
                !expense.isPersonal, expense.amount > 0
            else {
                return nil
            }
            seen.insert(expense.title)
            return (expense.title, expense.category, expense.amount)
        }
        .prefix(4).map { $0 }
    }

    /// Categories families add most, offered one tap away.
    static let suggestedCategories: [(name: String, symbol: String, color: Color)] = [
        ("Okul", "graduationcap", Color(red: 0.20, green: 0.40, blue: 0.80)),
        ("Çocuk", "figure.and.child.holdinghands", Color(red: 0.85, green: 0.45, blue: 0.20)),
        ("Kira", "house", Color(red: 0.45, green: 0.35, blue: 0.25)),
        ("Kredi", "banknote", Color(red: 0.35, green: 0.35, blue: 0.40)),
        ("Evcil hayvan", "pawprint", Color(red: 0.55, green: 0.40, blue: 0.20)),
        ("Giyim", "tshirt", Color(red: 0.60, green: 0.30, blue: 0.55)),
        ("Bağış", "heart", Color(red: 0.80, green: 0.25, blue: 0.35)),
    ]

    var availableSuggestions: [(name: String, symbol: String, color: Color)] {
        Self.suggestedCategories.filter { suggestion in
            !categories.contains { $0.name == suggestion.name }
        }
    }

    func addCategory(name: String, symbol: String, color: Color, limit: Decimal = 0) {
        guard !categories.contains(where: { $0.name == name }) else { return }
        categories.append(
            BudgetCategory(name: name, symbol: symbol, color: color, spent: 0, limit: limit))
    }

    /// Where automatic spending goes: the usual category, or "Diğer" once it was renamed or deleted.
    func categoryName(orOther name: String) -> String {
        categories.contains { $0.name == name } ? name : "Diğer"
    }

    /// The same, adding "Diğer" when it is missing: spending without a category shows up nowhere.
    private func existingCategory(_ name: String) -> String {
        let name = categoryName(orOther: name)
        if !categories.contains(where: { $0.name == name }) {
            categories.append(
                BudgetCategory(
                    name: name, symbol: "ellipsis.circle", color: .gray, spent: 0, limit: 0))
        }
        return name
    }

    /// Whether another category has this name, as stored or as shown in the app's language.
    func isCategoryNameTaken(_ name: String, besides category: BudgetCategory) -> Bool {
        let wanted = name.fitted(40).searchKey
        return categories.contains {
            $0.id != category.id
                && ($0.name.searchKey == wanted || $0.name.localizedIfBuiltIn.searchKey == wanted)
        }
    }

    /// Deleting a category never deletes spending: its records move to "Diğer".
    func deleteCategory(_ category: BudgetCategory) {
        _ = existingCategory("Diğer")
        // Once at the end, not after every record.
        isLoading = true
        for index in expenses.indices where expenses[index].category == category.name {
            expenses[index].category = "Diğer"
        }
        for index in installments.indices where installments[index].category == category.name {
            installments[index].category = "Diğer"
        }
        categories.removeAll { $0.id == category.id }
        isLoading = false
        addSampleSpending(category.spent, to: "Diğer")
        recalculate()
    }

    /// Edits a category or adds a new one. Its spending follows a changed name.
    func update(
        _ category: BudgetCategory, name: String, symbol: String, color: Color, limit: Decimal
    ) {
        let wanted = name.fitted(40)
        let isTaken = isCategoryNameTaken(wanted, besides: category)
        let name = wanted.isEmpty || isTaken ? category.name : wanted
        guard !name.isEmpty else { return }
        guard let index = categories.firstIndex(where: { $0.id == category.id }) else {
            categories.append(
                BudgetCategory(
                    id: category.id, name: name, symbol: symbol, color: color, spent: 0,
                    limit: limit))
            return
        }
        categories[index].name = name
        categories[index].symbol = symbol
        categories[index].color = color
        categories[index].limit = limit
        guard name != category.name else { return }
        isLoading = true
        for index in expenses.indices where expenses[index].category == category.name {
            expenses[index].category = name
        }
        for index in installments.indices where installments[index].category == category.name {
            installments[index].category = name
        }
        isLoading = false
        recalculate()
    }

    func expenseCount(in category: BudgetCategory) -> Int {
        expenses.filter { $0.category == category.name }.count
    }

    /// The last step, kept briefly so that the toast can take it back.
    struct Undo: Identifiable {
        let id = UUID()
        let message: String
        /// Another phone may record the same event under the same identifier. Such a step is sent
        /// once it cannot be taken back: undoing it later would delete the other member's record.
        let isShared: Bool
        /// Reverses the step record by record, so changes made by others in the meantime stay.
        fileprivate let revert: @MainActor (HouseholdStore) -> Void
    }
    var undo: Undo?

    func undoLast() {
        guard let last = undo else { return }
        undo = nil
        last.revert(self)
    }

    func offerUndo(
        _ message: String, isShared: Bool = false,
        revert: @escaping @MainActor (HouseholdStore) -> Void
    ) {
        undo = Undo(message: message, isShared: isShared, revert: revert)
    }

    func deleteWithUndo(_ expense: Expense) {
        guard let expense = expenses.first(where: { $0.id == expense.id }) else { return }
        let plan = installments.first { $0.id == expense.planID }
        let bill = subscriptions.first { $0.id == expense.subscriptionID }
        delete(expense)
        let message =
            plan == nil
            ? String(localized: "Harcama silindi") : String(localized: "Bütün taksitler silindi")
        offerUndo(message) { store in
            if let bill, let index = store.subscriptions.firstIndex(where: { $0.id == bill.id }) {
                store.subscriptions[index].lastPaid = bill.lastPaid
                store.subscriptions[index].amount = bill.amount
            }
            if let plan { store.save(plan, in: \.installments) }
            // Another member may have recorded the same payment again meanwhile.
            store.save(expense, in: \.expenses)
            store.expenses.sort { $0.date > $1.date }
            if !expense.isPersonal { store.addSampleSpending(expense.amount, to: expense.category) }
        }
    }

    /// Deletes a plan together with the share it put into spending, as the server does.
    func delete(_ plan: Installment) {
        if let expense = expenses.first(where: { $0.planID == plan.id }) {
            delete(expense)
        } else {
            installments.removeAll { $0.id == plan.id }
        }
    }

    /// Deletes a record and the instalment plan it started; a bill it paid is open again.
    func delete(_ expense: Expense) {
        guard let expense = expenses.first(where: { $0.id == expense.id }) else { return }
        if let plan = expense.planID { installments.removeAll { $0.id == plan } }
        expenses.removeAll { $0.id == expense.id }
        if !expense.isPersonal { addSampleSpending(-expense.amount, to: expense.category) }
        reopenBill(paidBy: expense)
    }

    private func payments(of bill: Subscription) -> [Expense] {
        expenses.filter { $0.subscriptionID == bill.id }
    }

    /// What was recorded as paid, as far back as this phone knows.
    func totalPaid(for bill: Subscription) -> Decimal {
        payments(of: bill).reduce(0) { $0 + $1.amount }
    }

    /// Only the latest payment of a bill says how far it is paid.
    private func reopenBill(paidBy expense: Expense) {
        guard let bill = expense.subscriptionID,
            !expenses.contains(where: { $0.subscriptionID == bill && $0.date > expense.date }),
            let index = subscriptions.firstIndex(where: { $0.id == bill }),
            let lastPaid = subscriptions[index].lastPaid
        else { return }
        let calendar = Calendar.current
        let previous = calendar.date(
            byAdding: subscriptions[index].month == nil ? .month : .year, value: -1, to: lastPaid)
        let added = calendar.startOfDay(for: subscriptions[index].since)
        subscriptions[index].lastPaid = previous.flatMap { $0 < added ? nil : $0 }
        // The estimate followed the deleted payment, unless it was corrected since.
        guard subscriptions[index].amount == expense.amount else { return }
        let before = payments(of: subscriptions[index]).max { $0.date < $1.date }
        if let before { subscriptions[index].amount = before.amount }
    }

    /// The sample's category totals are made up, so they are adjusted instead of recalculated.
    private func addSampleSpending(_ amount: Decimal, to category: String) {
        guard isSample, let index = categories.firstIndex(where: { $0.name == category }) else {
            return
        }
        categories[index].spent += amount
        // The chart ends at the amount written above it.
        let today = Calendar.current.component(.day, from: .now) - 1
        while dailySpending.count <= today { dailySpending.append(0) }
        dailySpending[today] += NSDecimalNumber(decimal: amount).doubleValue
    }

    func addToList(usual name: String) {
        guard waitingEntry(named: name) == nil else { return }
        let last = purchases.first { $0.name.searchKey == name.searchKey }
        addToList(
            name: name, quantity: last?.quantity ?? "", category: Aisle.guess(name).title)
    }

    func remember(search query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        recentSearches.removeAll { $0.searchKey == trimmed.searchKey }
        recentSearches.insert(trimmed, at: 0)
        recentSearches = Array(recentSearches.prefix(5))
    }

    /// An empty household, as right after it is created.
    init(householdName: String, members: [Member]) {
        self.householdName = householdName
        self.members = members
    }

    // MARK: Derived

    /// Spending of this month whose category is gone or was never chosen.
    var uncategorizedSpent: Decimal = 0
    var spentThisMonth: Decimal { categories.reduce(uncategorizedSpent) { $0 + $1.spent } }
    var activeInstallments: [Installment] { installments.filter(\.isActive) }
    var installmentsThisMonth: Decimal { activeInstallments.reduce(0) { $0 + $1.monthly } }
    var subscriptionsMonthly: Decimal { subscriptions.reduce(0) { $0 + $1.monthlyAmount } }
    /// Change against last month as a ratio (−0.14 = 14% less).
    var changeFromLastMonth: Double? {
        guard lastMonthSpent > 0 else { return nil }
        return NSDecimalNumber(decimal: (spentThisMonth - lastMonthSpent) / lastMonthSpent)
            .doubleValue
    }
    /// Out of stock first, then the lowest relative to its minimum.
    var lowStock: [StockItem] {
        stock.filter(\.isLow).sorted { lhs, rhs in
            if (lhs.quantity == 0) != (rhs.quantity == 0) { return lhs.quantity == 0 }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
    var monthName: String { Date.now.formatted(.dateTime.month(.wide)) }
    var upcomingTotal: Decimal { payments.reduce(0) { $0 + $1.amount } }
    var watchedCategories: [BudgetCategory] {
        categories.filter(\.isNearLimit).sorted { $0.ratio > $1.ratio }
    }
    var expiringWarranties: [Belonging] {
        belongings.filter {
            (0..<60 * 60 * 24 * 31).contains($0.warrantyEnds?.timeIntervalSinceNow ?? .infinity)
        }
    }

    struct SpendPoint { let day: Date; let amount: Double }

    /// Spending per day of the month, from the 1st.
    var dailySpending: [Double] = []
    /// Shared spending the settlement counts, with the shares of earlier instalment purchases.
    var settlementExpenses: [Expense] = []

    /// Cumulative spending from the 1st of the month to today.
    var cumulativeSpending: [SpendPoint] {
        guard !isFresh else { return [] }
        let calendar = Calendar.current
        let today = calendar.component(.day, from: .now)
        let start =
            calendar.date(from: calendar.dateComponents([.year, .month], from: .now)) ?? .now
        var total = 0.0
        return (0..<today).map { index in
            total += index < dailySpending.count ? dailySpending[index] : 0
            let day = calendar.date(byAdding: .day, value: index, to: start) ?? start
            return SpendPoint(day: day, amount: total)
        }
    }

    /// An even pace from zero to the monthly budget on the last day.
    var budgetPace: [SpendPoint] {
        let calendar = Calendar.current
        let start =
            calendar.date(from: calendar.dateComponents([.year, .month], from: .now)) ?? .now
        let length = calendar.range(of: .day, in: .month, for: .now)?.count ?? 30
        let end = calendar.date(byAdding: .day, value: length - 1, to: start) ?? start
        let budget = NSDecimalNumber(decimal: monthlyBudget).doubleValue
        return [SpendPoint(day: start, amount: 0), SpendPoint(day: end, amount: budget)]
    }

    var plannedByToday: Decimal {
        let calendar = Calendar.current
        let length = calendar.range(of: .day, in: .month, for: .now)?.count ?? 30
        let today = calendar.component(.day, from: .now)
        return monthlyBudget * Decimal(today) / Decimal(length)
    }

    struct UpcomingEvent: Identifiable {
        var id: String {
            paymentID?.uuidString ?? "\(title) \(date.timeIntervalSince1970)"
        }
        let date: Date
        let title: String
        let detail: String
        let amount: Decimal?
        let symbol: String
        /// The bill or the card statement behind it.
        var paymentID: UUID?
        /// The belonging whose warranty ends.
        var belongingID: Belonging.ID?
    }

    /// Payments, reminders and warranty ends on one timeline, soonest first.
    var upcoming: [UpcomingEvent] {
        let fromPayments = payments.map {
            UpcomingEvent(
                date: $0.due, title: $0.title,
                detail: $0.isOverdue(on: .now)
                    ? String(localized: "Gecikti") : String(localized: "Ödeme"),
                amount: $0.amount, symbol: $0.symbol, paymentID: $0.id
            )
        }
        let fromReminders = reminders.map {
            UpcomingEvent(
                date: $0.due, title: $0.title, detail: $0.detail, amount: nil, symbol: $0.symbol,
                belongingID: $0.id)
        }
        return (fromPayments + fromReminders).sorted { $0.date < $1.date }.prefix(5).map { $0 }
    }

    struct Activity: Identifiable, Hashable {
        var id = UUID()
        let member: Member
        let text: String
        let date: Date
    }

    var activity: [Activity] = []
    var cartCount: Int { shopping.filter(\.isInCart).count }
    /// The next date `day` falls on. Paydays move off weekends; bills keep their day.
    static func nextOccurrence(
        of day: Int, after date: Date = .now, isPayday: Bool = true
    ) -> Date {
        let today = Calendar.current.startOfDay(for: date)
        // A payday early next month can be moved into this one.
        return (0...2)
            .compactMap { occurrence(of: day, monthOffset: $0, from: today, isPayday: isPayday) }
            .first { $0 > today } ?? today
    }

    /// `day` in one month, clamped to short months. A payday on a weekend moves back to Friday
    /// (Turkish banks pay on the previous working day).
    private static func occurrence(
        of day: Int, monthOffset: Int, from today: Date, isPayday: Bool
    ) -> Date? {
        let calendar = Calendar.current
        guard let month = calendar.date(byAdding: .month, value: monthOffset, to: today),
            let range = calendar.range(of: .day, in: .month, for: month)
        else { return nil }
        var parts = calendar.dateComponents([.year, .month], from: month)
        parts.day = min(day, range.count)
        guard let candidate = calendar.date(from: parts) else { return nil }
        guard isPayday else { return candidate }
        let daysBack =
            switch calendar.component(.weekday, from: candidate) {
            case 7: 1
            case 1: 2
            default: 0
            }
        return calendar.date(byAdding: .day, value: -daysBack, to: candidate)
    }

    /// What can be spent per day. Without an account balance the budget is all there is to go by.
    var dailyAllowance: Decimal {
        guard !tracksCash else { return safeToSpend.perDay }
        return max(0, monthlyBudget - spentThisMonth) / Decimal(daysLeftInMonth)
    }

    /// Including today.
    var daysLeftInMonth: Int {
        let calendar = Calendar.current
        let length = calendar.range(of: .day, in: .month, for: .now)?.count ?? 30
        return max(1, length - calendar.component(.day, from: .now) + 1)
    }

    var safeToSpend: SafeToSpend { safeToSpend(on: .now) }

    func safeToSpend(on now: Date) -> SafeToSpend {
        let calendar = Calendar.current
        let period = incomePeriod(on: now)
        let days = max(
            1,
            calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: period.end).day
                ?? 1)

        var lines: [SafeToSpend.Line] = []
        var bills: [Decimal] = []
        for payment in period.payments {
            switch payment.source {
            case .statement(let statement):
                lines.append(
                    .init(
                        title: String(localized: "\(statement.bank) ekstresi"),
                        amount: payment.amount))
            case .bill: bills.append(payment.amount)
            }
        }
        if !bills.isEmpty {
            lines.append(
                .init(
                    title: String(localized: "\(bills.count) fatura ve abonelik"),
                    amount: bills.reduce(0, +)))
        }
        // What was already moved to savings this month left the cash; it is not set aside twice.
        // Nothing links a transfer to a goal, so it is taken to be in what the nearest ones have.
        var moved = movedToSavings(inMonthOf: now)
        var goalShare: Decimal = 0
        for goal in goals.sorted(by: { $0.deadline < $1.deadline }) where !goal.isPastDeadline {
            let contributed = min(moved, goal.saved)
            goalShare += goal.needed(contributed: contributed)
            moved -= contributed
        }
        goalShare = max(0, goalShare - moved)
        if goalShare > 0 {
            lines.append(
                .init(title: String(localized: "Birikim hedefleri (bu ay)"), amount: goalShare))
        }
        return SafeToSpend(
            cash: isFresh ? 0 : cashOnHand, deductions: isFresh ? [] : lines,
            buffer: isFresh ? 0 : safetyBuffer,
            nextIncome: period.nextIncome, nextIncomeDate: period.end, days: days)
    }

    /// Against the same days of last month, not the whole month (nil when there is no history).
    var changeFromSamePeriod: Double? {
        guard lastMonthSamePeriodSpent > 0 else { return nil }
        return NSDecimalNumber(
            decimal: (spentThisMonth - lastMonthSamePeriodSpent) / lastMonthSamePeriodSpent
        ).doubleValue
    }

    var adults: [Member] { members.filter(\.isAdult) }

    /// Net of this month's transfers from spendable money into savings.
    private func movedToSavings(inMonthOf now: Date) -> Decimal {
        let month = Installment.monthIndex(now)
        let moved = transfers.filter { Installment.monthIndex($0.date) == month }.reduce(
            Decimal(0)
        ) { total, transfer in
            guard let from = account(transfer.from), let to = account(transfer.to) else {
                return total
            }
            if from.isSpendable, to.kind == .savings { return total + transfer.amount }
            if from.kind == .savings, to.isSpendable { return total - transfer.amount }
            return total
        }
        return max(0, moved)
    }

    /// Each adult's share of shared spending under the household's split rule.
    func share(of member: Member) -> Double { share(of: member, among: adults) }

    private func share(of member: Member, among adults: [Member]) -> Double {
        guard adults.contains(member) else { return 0 }
        switch splitRule {
        case .equal:
            return 1 / Double(adults.count)
        case .byIncome:
            let total = incomes.filter { adults.contains($0.member) }
                .reduce(Decimal(0)) { $0 + $1.amount }
            let own = incomes.filter { $0.member == member }.reduce(Decimal(0)) { $0 + $1.amount }
            return total > 0
                ? NSDecimalNumber(decimal: own / total).doubleValue : 1 / Double(adults.count)
        }
    }

    struct Balance: Identifiable {
        var id: Member.ID { member.id }
        let member: Member
        let paid: Decimal
        let owes: Decimal
        /// Settlement payments made minus those received.
        let settled: Decimal
        var net: Decimal { paid - owes + settled }
    }

    /// Where everybody stands on shared and partners-only spending since the settlement started:
    /// what is not paid back stays open from month to month.
    var balances: [Balance] {
        // Somebody who has left can no longer pay or be paid, and household money is nobody's.
        let shared = (isSample ? expenses : settlementExpenses).filter {
            $0.visibility != .personal && $0.paidBy != .former && !$0.isSharedMoney
        }
        let adults = adults
        // Usually one group: everybody.
        var totals: [[Member]: Decimal] = [:]
        for expense in shared { totals[sharers(of: expense), default: 0] += expense.amount }
        let payments = settlementPayments.filter {
            adults.contains($0.from) && adults.contains($0.to)
        }
        return adults.map { member in
            let paid = shared.filter { $0.paidBy == member }.reduce(Decimal(0)) { $0 + $1.amount }
            let owes = totals.reduce(Decimal(0)) {
                $0 + $1.value * Decimal(share(of: member, among: $1.key))
            }
            let settled = payments.reduce(Decimal(0)) {
                $0 + ($1.from == member ? $1.amount : 0) - ($1.to == member ? $1.amount : 0)
            }
            return Balance(member: member, paid: paid, owes: owes, settled: settled)
        }
    }

    /// The adults who split it: whoever had joined when it was spent or recorded, whichever came
    /// later, and always the one who paid.
    private func sharers(of expense: Expense) -> [Member] {
        let day = max(expense.date, expense.createdAt)
        let sharers = adults.filter { member in
            guard member != expense.paidBy, let joined = member.joinedAt else { return true }
            return day >= dayCalendar.startOfDay(for: joined)
        }
        return sharers.isEmpty ? adults : sharers
    }

    /// An account missing here is somebody else's personal one.
    private func isShared(_ account: Account.ID?) -> Bool {
        account.flatMap(self.account).map { !$0.isPersonal } ?? false
    }

    /// What `transfer` still comes to: the other member may have recorded it meanwhile.
    func owed(_ transfer: Transfer) -> Decimal {
        settlements.first { $0.id == transfer.id }?.amount ?? 0
    }

    /// Records that `transfer` was paid, fully or in part.
    func settle(_ transfer: Transfer, amount: Decimal, now: Date = .now) {
        let amount = Decimal(kurus: min(amount, owed(transfer)).kurus)
        guard amount > 0 else { return }
        let day = CalendarDay(now, calendar: dayCalendar).text
        let sharedID = UUID(
            sharedBy: "settled \(transfer.from.id) \(transfer.to.id) \(amount.kurus) \(day)")
        // The same amount once more on the same day is another payment.
        let isNew = !settlementPayments.contains { $0.id == sharedID }
        let payment = SettlementPayment(
            id: isNew ? sharedID : UUID(), from: transfer.from, to: transfer.to, amount: amount,
            date: now)
        settlementPayments.insert(payment, at: 0)
        offerUndo(String(localized: "Ödeme kaydedildi"), isShared: true) { store in
            store.settlementPayments.removeAll { $0.id == payment.id }
        }
    }

    func deleteWithUndo(_ transfer: AccountTransfer) {
        guard let index = transfers.firstIndex(where: { $0.id == transfer.id }) else { return }
        let removed = transfers.remove(at: index)
        offerUndo(String(localized: "Transfer silindi")) { store in
            store.transfers.append(removed)
            store.transfers.sort { $0.date > $1.date }
        }
    }

    func deleteWithUndo(_ payment: SettlementPayment) {
        guard let index = settlementPayments.firstIndex(where: { $0.id == payment.id }) else {
            return
        }
        let removed = settlementPayments.remove(at: index)
        offerUndo(String(localized: "Ödeme silindi")) { store in
            store.save(removed, in: \.settlementPayments)
            store.settlementPayments.sort { $0.date > $1.date }
        }
    }

    struct Transfer: Identifiable {
        var id: String { "\(from.id)-\(to.id)" }
        let from: Member
        let to: Member
        let amount: Decimal
    }

    /// Who pays whom so that everybody is even (within ₺1): the largest debt goes to whoever is
    /// owed the most, until nothing is left.
    var settlements: [Transfer] {
        var open = balances.map { (member: $0.member, net: $0.net) }
        var settlements: [Transfer] = []
        while let debtor = open.indices.min(by: { open[$0].net < open[$1].net }),
            let creditor = open.indices.max(by: { open[$0].net < open[$1].net })
        {
            let amount = min(-open[debtor].net, open[creditor].net)
            guard debtor != creditor, amount >= 1 else { break }
            settlements.append(
                Transfer(from: open[debtor].member, to: open[creditor].member, amount: amount))
            open[debtor].net += amount
            open[creditor].net -= amount
        }
        return settlements
    }

    func isOnList(_ item: StockItem) -> Bool {
        shopping.contains { $0.linkedStockID == item.id }
    }

    /// To buy or already in the cart: either way it needs no suggestion.
    func isOnList(named name: String) -> Bool {
        let key = name.searchKey
        return shopping.contains { $0.name.searchKey == key }
    }

    // MARK: Actions

    func addToList(_ item: StockItem) {
        guard !isOnList(item) else { return }
        shopping.append(
            ShoppingEntry(
                name: item.name, quantity: "1 \(item.unit)",
                category: Aisle.guess(item.name).title,
                addedBy: me,
                linkedStockID: item.id))
    }

    /// The entry still to be bought under this name, however it is written.
    func waitingEntry(named name: String) -> ShoppingEntry? {
        let key = name.searchKey
        return shopping.first { !$0.isInCart && $0.name.searchKey == key }
    }

    /// Puts a product on the list, or raises the quantity of the entry already waiting for it.
    func addToList(name: String, quantity: String = "", category: String = Aisle.other.title) {
        let name = name.fitted(80)
        guard !name.isEmpty else { return }
        if let waiting = waitingEntry(named: name) {
            update(
                waiting, name: waiting.name,
                quantity: Self.combined(waiting.quantity, adding: quantity),
                category: waiting.category)
            return
        }
        let stocked = stock.filter { $0.name.searchKey == name.searchKey }
        shopping.append(
            ShoppingEntry(
                name: name, quantity: quantity.fitted(20), category: category, addedBy: me,
                // Two stock items of the same name: guessing could fill the wrong one.
                linkedStockID: stocked.count == 1 ? stocked[0].id : nil))
    }

    /// Adds a new record or replaces the one with the same id.
    func save<Item: Identifiable>(
        _ item: Item, in list: ReferenceWritableKeyPath<HouseholdStore, [Item]>
    ) {
        if let index = self[keyPath: list].firstIndex(where: { $0.id == item.id }) {
            self[keyPath: list][index] = item
        } else {
            self[keyPath: list].append(item)
        }
    }

    /// A form that was open while somebody paid the statement corrects it without reopening it.
    func save(_ statement: CardStatement) {
        guard let index = paidStatements.firstIndex(where: { $0.id == statement.id }) else {
            return save(statement, in: \.statements)
        }
        paidStatements[index].bank = statement.bank
        paidStatements[index].amountKurus = statement.amount.kurus
        paidStatements[index].dueOn = CalendarDay(statement.due, calendar: dayCalendar)
        recalculate()
    }

    /// The list is sorted, so a new product can land off screen: the notice confirms it.
    func addStock(_ item: StockItem) {
        stock.append(item)
        offerUndo(String(localized: "\(item.name) stoğa eklendi")) { store in
            store.stock.removeAll { $0.id == item.id }
        }
    }

    func delete<Item: Identifiable>(
        _ item: Item, from list: ReferenceWritableKeyPath<HouseholdStore, [Item]>
    ) {
        self[keyPath: list].removeAll { $0.id == item.id }
    }

    func toggleCart(_ entry: ShoppingEntry) {
        guard let index = shopping.firstIndex(where: { $0.id == entry.id }) else { return }
        // Changed aside and put back once: the derived numbers follow every write to the list.
        var changed = shopping[index]
        changed.isInCart.toggle()
        changed.inCartAt = changed.isInCart ? .now : nil
        shopping[index] = changed
    }

    func remove(_ entry: ShoppingEntry) {
        guard let index = shopping.firstIndex(where: { $0.id == entry.id }) else { return }
        let removed = shopping.remove(at: index)
        offerUndo(String(localized: "\(removed.name) listeden silindi")) { store in
            store.shopping.insert(removed, at: min(index, store.shopping.count))
        }
    }

    /// Corrects what a list item says; who added it and whether it is in the cart stay.
    func update(_ entry: ShoppingEntry, name: String, quantity: String, category: String) {
        let name = name.fitted(80)
        guard !name.isEmpty, let index = shopping.firstIndex(where: { $0.id == entry.id })
        else { return }
        var changed = shopping[index]
        changed.name = name
        changed.quantity = quantity.fitted(20)
        changed.category = category
        shopping[index] = changed
    }

    func adjust(_ item: StockItem, by delta: Int) {
        guard let index = stock.firstIndex(where: { $0.id == item.id }) else { return }
        stock[index].quantity = max(0, stock[index].quantity + delta)
    }

    /// Moves bought items into stock and records one shared expense.
    func finishShopping(
        addToStock: Set<ShoppingEntry.ID>, total: Decimal, from account: Account.ID? = nil
    ) {
        let bought = shopping.filter(\.isInCart)
        var stocked: [(StockItem.ID, Int)] = []
        for entry in bought where addToStock.contains(entry.id) {
            if let stockID = entry.linkedStockID,
                let index = stock.firstIndex(where: { $0.id == stockID })
            {
                stock[index].quantity += entry.boughtCount
                stocked.append((stockID, entry.boughtCount))
            }
        }
        shopping.removeAll(where: \.isInCart)
        let purchasesBefore = purchases
        for entry in bought { rememberPurchase(of: entry) }
        undo = nil
        if total > 0 {
            addExpense(
                title: String(localized: "Market alışverişi"), amount: total,
                category: existingCategory("Market"), from: account,
                sharedID: UUID(sharedBy: "receipt", of: bought.map(\.id)))
        }
        let done = [
            String(localized: "Alışveriş bitti"),
            total > 0 && !hidesAmounts ? total.lira : nil,
            stocked.isEmpty ? nil : String(localized: "stoğa eklenen: \(stocked.count)"),
        ]
        offerUndo(done.compactMap(\.self).joined(separator: " · "), isShared: true) {
            [added = undo, stocked] store in
            added?.revert(store)
            for (id, count) in stocked {
                if let item = store.stock.first(where: { $0.id == id }) {
                    store.adjust(item, by: -count)
                }
            }
            store.shopping.append(contentsOf: bought)
            store.purchases = purchasesBefore
        }
    }

    private func rememberPurchase(of entry: ShoppingEntry) {
        let name = entry.name
        let quantity = entry.quantity.isEmpty ? nil : entry.quantity
        if let index = purchases.firstIndex(where: { $0.name.searchKey == name.searchKey }) {
            purchases[index].count += 1
            purchases[index].lastBought = .now
            purchases[index].quantity = quantity ?? purchases[index].quantity
        } else {
            purchases.append(Purchase(name: name, quantity: quantity))
        }
        // Enough to know what is usual, without growing for years.
        if purchases.count > 200 {
            purchases = Array(purchases.sorted { $0.lastBought > $1.lastBought }.prefix(200))
        }
    }

    func addExpense(
        title: String, amount: Decimal, category: String, visibility: Visibility = .household,
        paidBy: Member? = nil, date: Date = .now, planID: Installment.ID? = nil,
        from account: Account.ID? = nil, bill: Subscription.ID? = nil, sharedID: UUID? = nil
    ) {
        // Nobody else can have paid for what only I may see.
        let payer = visibility == .personal ? me : paidBy ?? me
        let isNew = !expenses.contains { $0.id == sharedID }
        let expense = Expense(
            id: (isNew ? sharedID : nil) ?? UUID(),
            title: title, category: category, amount: amount, date: date, paidBy: payer,
            visibility: visibility, planID: planID, ownerID: me.id, accountID: account,
            subscriptionID: bill, isSharedMoney: isShared(account))
        expenses.insert(expense, at: 0)
        if visibility != .personal { addSampleSpending(amount, to: category) }
        let name = category.localizedIfBuiltIn
        let message =
            hidesAmounts
            ? String(localized: "\(name) eklendi")
            : String(localized: "\(amount.lira) \(name) eklendi")
        offerUndo(
            [message, whatIsLeft(after: expense)].compactMap(\.self).joined(separator: " · ")
        ) { $0.delete(expense) }
    }

    /// What the category still allows this month; nil when there is no limit to compare with.
    private func whatIsLeft(after expense: Expense) -> String? {
        guard !hidesAmounts, !expense.isPersonal,
            Installment.monthIndex(expense.date) == Installment.monthIndex(.now),
            let category = categories.first(where: { $0.name == expense.category }),
            category.limit > 0
        else { return nil }
        let left = category.limit - category.spent
        return left >= 0
            ? String(localized: "kalan \(left.lira)")
            : String(localized: "limit \((-left).lira) aşıldı")
    }

    /// Puts a corrected record in place of the old one.
    func update(_ expense: Expense) {
        guard let index = expenses.firstIndex(where: { $0.id == expense.id }) else { return }
        let old = expenses[index]
        var new = expense
        // Nobody else can have paid for what only I may see.
        if new.isPersonal { new.paidBy = me }
        // Another source was chosen, e.g. the card.
        if new.accountID != old.accountID { new.isSharedMoney = isShared(new.accountID) }
        if let plan = installments.firstIndex(where: { $0.id == old.planID }) {
            // The first share and its date follow from the purchase.
            new.amount = old.amount
            new.date = old.date
            var purchase = installments[plan]
            purchase.title = new.title
            purchase.category = new.category
            purchase.visibility = new.visibility
            purchase.paidBy = new.paidBy
            installments[plan] = purchase
        }
        expenses[index] = new
        if !old.isPersonal { addSampleSpending(-old.amount, to: old.category) }
        if !new.isPersonal { addSampleSpending(new.amount, to: new.category) }
    }

    /// Says what was saved, so that a mistyped amount is noticed at once.
    func updateWithUndo(_ new: Expense) {
        guard let old = expenses.first(where: { $0.id == new.id }), old != new else { return }
        update(new)
        let name = new.title.isEmpty ? new.category.localizedIfBuiltIn : new.title
        let notice =
            hidesAmounts
            ? String(localized: "\(name) güncellendi")
            : String(localized: "\(name) güncellendi: \(new.amount.lira)")
        offerUndo(notice) { store in
            guard var current = store.expenses.first(where: { $0.id == new.id }) else { return }
            // Only what this correction changed: someone else may have corrected the rest since.
            func restore<Value: Equatable>(_ field: WritableKeyPath<Expense, Value>) {
                if old[keyPath: field] != new[keyPath: field],
                    current[keyPath: field] == new[keyPath: field]
                {
                    current[keyPath: field] = old[keyPath: field]
                }
            }
            restore(\.title)
            restore(\.category)
            restore(\.amount)
            restore(\.date)
            restore(\.paidBy)
            restore(\.visibility)
            restore(\.accountID)
            store.update(current)
        }
    }

    /// Part of a receipt that belongs to another category.
    struct ReceiptPart: Identifiable, Equatable {
        let id = UUID()
        var category: String
        var amount: Decimal?

        init(category: String, amount: Decimal? = nil) {
            self.category = category
            self.amount = amount
        }
    }

    /// Records one receipt as an expense per category; what the parts leave stays in `category`.
    func addSplitExpense(
        title: String, total: Decimal, category: String, parts: [ReceiptPart],
        visibility: Visibility = .household, paidBy: Member? = nil, date: Date = .now,
        from account: Account.ID? = nil
    ) {
        let parts = parts.compactMap { part in part.amount.map { (part.category, $0) } }
            .filter { $0.1 > 0 }
        let rest = total - parts.reduce(0) { $0 + $1.1 }
        guard rest >= 0 else { return }
        var steps: [Undo] = []
        for (category, amount) in parts + (rest > 0 ? [(category, rest)] : []) {
            addExpense(
                title: title, amount: amount, category: category, visibility: visibility,
                paidBy: paidBy, date: date, from: account)
            if let undo { steps.append(undo) }
        }
        guard steps.count > 1 else { return }
        let name = title.localizedIfBuiltIn
        offerUndo(String(localized: "\(name) \(steps.count) kategoriye bölündü")) { [steps] store in
            for step in steps { step.revert(store) }
        }
    }

    /// Records a purchase in instalments: only the first share counts in this period (FR-074).
    func addInstallmentPurchase(
        title: String, total: Decimal, count: Int, card: String, category: String,
        visibility: Visibility, paidBy: Member?, date: Date
    ) {
        let shares = Installment.shares(of: total, count: count)
        guard shares.count > 1 else { return }
        let plan = Installment(
            title: title, card: card, category: category, monthly: shares[1], totalCount: count,
            startedOn: date, visibility: visibility,
            paidBy: visibility == .personal ? me : paidBy ?? me, ownerID: me.id,
            createdAt: .now)
        installments.append(plan)
        addExpense(
            title: title, amount: shares[0], category: category, visibility: visibility,
            paidBy: paidBy, date: date, planID: plan.id)
        // The first share alone would look like a wrong amount.
        let notice =
            hidesAmounts
            ? String(localized: "\(count) taksit eklendi")
            : String(localized: "\(total.lira) · \(count) taksit eklendi")
        offerUndo(notice) { [added = undo] in added?.revert($0) }
    }

    /// Paying a card statement moves money; it is not a new expense (ADR-0009, AC-3).
    /// - Parameter amount: What was really paid; everything still open when nil.
    func markPaid(
        _ statement: CardStatement, amount: Decimal? = nil, on date: Date = .now,
        from account: Account.ID? = nil
    ) {
        // The form may have been open while someone corrected the statement or paid a part of it.
        guard let index = statements.firstIndex(where: { $0.id == statement.id }) else { return }
        let open = statements[index]
        let amount = amount ?? open.amount
        let day = CalendarDay(date, calendar: dayCalendar)
        if amount < open.amount {
            pay(amount, of: open, on: day, from: account)
            return
        }
        guard var record = snapshot.statements.first(where: { $0.id == open.id }) else { return }
        record.amountKurus = amount.kurus
        record.paidOn = day
        record.paidAccountId = account
        paidStatements.append(record)
        statements.remove(at: index)
        offerUndo(String(localized: "\(open.bank) ekstresi ödendi"), isShared: true) { store in
            store.paidStatements.removeAll { $0.id == open.id }
            if !store.statements.contains(where: { $0.id == open.id }) {
                store.statements.append(open)
            }
        }
    }

    /// Records a part as a paid statement of its own; the statement stays open with the rest. That
    /// way a payment in full from another phone meets the rest, and no payment replaces another.
    private func pay(
        _ amount: Decimal, of open: CardStatement, on day: CalendarDay, from account: Account.ID?
    ) {
        // Two phones that record the same part record it once.
        var id = UUID(sharedBy: "part \(amount.kurus) of \(open.amount.kurus) \(open.id)")
        if paidStatements.contains(where: { $0.id == id }) { id = UUID() }
        paidStatements.append(
            StatementRecord(
                id: id, bank: open.bank, amountKurus: amount.kurus,
                dueOn: CalendarDay(open.due, calendar: dayCalendar), paidOn: day,
                paidAccountId: account))
        var rest = open
        rest.amount -= amount
        save(rest, in: \.statements)
        // Without the amount: the notice also shows while amounts are hidden.
        let notice = String(
            localized: "\(open.bank) ekstresinin bir kısmı ödendi, kalanı bekliyor")
        offerUndo(notice, isShared: true) { store in
            store.paidStatements.removeAll { $0.id == id }
            if let index = store.statements.firstIndex(where: { $0.id == open.id }) {
                store.statements[index].amount += amount
            } else {
                // The rest was paid meanwhile, so only this part is owed again.
                store.statements.append(
                    CardStatement(id: id, bank: open.bank, amount: amount, due: open.due))
            }
        }
    }

    /// Takes one of the member's own shared records out of the shared budget.
    func makePersonal(_ expense: Expense) {
        guard canMakePersonal(expense) else { return }
        var personal = expense
        personal.visibility = .personal
        update(personal)
    }

    func canMakePersonal(_ expense: Expense) -> Bool {
        expense.paidBy == me && !expense.isPersonal && (expense.ownerID ?? me.id) == me.id
    }

    /// Whether a listed payment can be marked: a statement always, a bill once its day is near.
    func canBePaid(_ payment: UpcomingPayment) -> Bool {
        subscriptions.first { $0.id == payment.id }?.canBePaid(on: .now) ?? true
    }

    /// Writes this month's payment as spending and moves the bill to its next date.
    /// - Parameter amount: What was really paid, when it differs; it becomes the next estimate.
    func markPaid(
        _ subscription: Subscription, amount: Decimal? = nil, on date: Date = .now,
        from account: Account.ID? = nil
    ) {
        guard let index = subscriptions.firstIndex(where: { $0.id == subscription.id }),
            subscriptions[index].canBePaid(on: .now)
        else { return }
        let before = subscriptions[index]
        let amount = amount ?? before.amount
        let due = before.due(on: .now)
        let dueDay = CalendarDay(due, calendar: dayCalendar).text
        subscriptions[index].lastPaid = due
        subscriptions[index].amount = amount
        addExpense(
            title: before.name, amount: amount, category: existingCategory("Faturalar"),
            date: date, from: account, bill: before.id,
            sharedID: UUID(sharedBy: "paid \(before.id) \(dueDay)"))
        offerUndo(String(localized: "\(before.name) ödendi"), isShared: true) {
            [added = undo] store in
            added?.revert(store)
            if let index = store.subscriptions.firstIndex(where: { $0.id == before.id }) {
                store.subscriptions[index].lastPaid = before.lastPaid
                store.subscriptions[index].amount = before.amount
            }
        }
    }

    /// Changes a bill's name, amount, day and symbol. Its history stays.
    func update(
        _ subscription: Subscription, name: String, amount: Decimal, day: Int,
        month: Int? = nil, symbol: String, now: Date = .now
    ) {
        guard let index = subscriptions.firstIndex(where: { $0.id == subscription.id }) else {
            return
        }
        var bill = subscriptions[index].rescheduled(day: day, month: month, on: now)
        let name = name.fitted(80)
        if !name.isEmpty { bill.name = name }
        bill.amount = amount
        bill.symbol = symbol
        subscriptions[index] = bill
    }

    /// What the records add up to in the current month. Refunds are negative and reduce the total.
    func monthSummary(of expenses: [Expense]) -> (count: Int, total: Decimal) {
        let thisMonth = expenses.filter {
            dayCalendar.isDate($0.date, equalTo: .now, toGranularity: .month)
        }
        return (thisMonth.count, thisMonth.reduce(0) { $0 + $1.amount })
    }

    /// Closes the first-run card for this household on this phone, for good.
    func dismissSetupCard() {
        UserDefaults.standard.set(true, forKey: Self.setupCardDismissedKey(for: householdID))
        isSetupCardDismissed = true
    }

    static func setupCardDismissedKey(for household: UUID) -> String {
        "setup.dismissed.\(household.uuidString)"
    }

    private static func isSetupCardDismissed(for household: UUID) -> Bool {
        UserDefaults.standard.bool(forKey: setupCardDismissedKey(for: household))
    }
}

extension Sequence where Element: Hashable {
    /// The elements in order, each only once.
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
