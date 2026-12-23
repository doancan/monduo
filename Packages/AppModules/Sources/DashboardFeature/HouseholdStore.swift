import Core
import Observation
import SwiftUI

/// The household's data and the rules on top of it, shared by every tab. Held in memory only:
/// each area moves to its own repository as it is connected to the backend.
@Observable
final class HouseholdStore {
    let householdName: String
    /// True for made-up data, which the app labels as such.
    var isSample = false
    let members: [Member]
    /// The signed-in member; listed first.
    var me: Member { members[0] }

    var shopping: [ShoppingEntry] = []
    var stock: [StockItem] = []
    var belongings: [Belonging] = []
    var expenses: [Expense] = []
    var categories: [BudgetCategory] = []
    var payments: [UpcomingPayment] = []
    var reminders: [Reminder] = []
    var installments: [Installment] = []
    var subscriptions: [Subscription] = []
    var statements: [CardStatement] = []
    var goals: [SavingsGoal] = []
    static let limitWarningRatio = 0.8
    var incomes: [IncomeSource] = []
    /// Money in the members' current accounts today.
    var cashOnHand: Decimal = 0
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

    /// Hides money amounts: useful on a phone the family shares.
    var hidesAmounts = false
    /// The quick-add sheet, opened from the trailing + of any tab.
    var isQuickAddPresented = false
    var hasInvitedFamily: Bool { members.count > 1 }
    /// Things this household buys again and again.
    var usuals: [String] = []
    var recentSearches: [String] = []
    /// A household that has just been created: no list, stock or spending yet.
    var isFresh: Bool { shopping.isEmpty && stock.isEmpty && expenses.isEmpty }
    var setupSteps: [(title: String, detail: String, isDone: Bool)] {
        [
            ("Aileni davet et", "Liste ve bütçe herkesle paylaşılır", hasInvitedFamily),
            ("İlk ürünü listeye ekle", "Sağ üstteki + ile birkaç saniyede", !shopping.isEmpty),
            ("Aylık bütçeni belirle", "Harcadıkça ayın gidişatını görürsün", false),
        ]
    }

    /// Recently used merchants for one-tap entry, newest first, without duplicates.
    var recentMerchants: [(title: String, category: String, amount: Decimal)] {
        var seen = Set<String>()
        return expenses.compactMap { expense in
            guard !seen.contains(expense.title), expense.visibility != .personal else { return nil }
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

    func addCategory(name: String, symbol: String, color: Color, limit: Decimal = 1_000) {
        guard !categories.contains(where: { $0.name == name }) else { return }
        categories.append(
            BudgetCategory(name: name, symbol: symbol, color: color, spent: 0, limit: limit))
    }

    /// Deleting a category never deletes spending: its records move to "Diğer".
    func deleteCategory(_ category: BudgetCategory) {
        if !categories.contains(where: { $0.name == "Diğer" }) {
            categories.append(
                BudgetCategory(
                    name: "Diğer", symbol: "ellipsis.circle", color: .gray, spent: 0, limit: 0))
        }
        for index in expenses.indices where expenses[index].category == category.name {
            expenses[index].category = "Diğer"
        }
        if let other = categories.firstIndex(where: { $0.name == "Diğer" }) {
            categories[other].spent += category.spent
        }
        categories.removeAll { $0.id == category.id }
    }

    func expenseCount(in category: BudgetCategory) -> Int {
        expenses.filter { $0.category == category.name }.count
    }

    /// The last expense added from quick add, kept briefly so the toast can undo it.
    var lastAdded: Expense?

    /// The instalment plan created together with `lastAdded`, if any.
    private var lastAddedPlan: Installment.ID?

    func undoLastAdded() {
        guard let last = lastAdded else { return }
        if let plan = lastAddedPlan { installments.removeAll { $0.id == plan } }
        lastAddedPlan = nil
        expenses.removeAll { $0.id == last.id }
        if last.visibility != .personal,
            let index = categories.firstIndex(where: { $0.name == last.category })
        {
            categories[index].spent -= last.amount
        }
        lastAdded = nil
    }

    func addToList(usual name: String) {
        guard !shopping.contains(where: { $0.name == name && !$0.isInCart }) else { return }
        shopping.append(ShoppingEntry(name: name, quantity: "", category: "Diğer", addedBy: me))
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

    var spentThisMonth: Decimal { categories.reduce(0) { $0 + $1.spent } }
    var installmentsThisMonth: Decimal { installments.reduce(0) { $0 + $1.monthly } }
    var subscriptionsMonthly: Decimal { subscriptions.reduce(0) { $0 + $1.amount } }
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
            ($0.warrantyEnds?.timeIntervalSinceNow ?? .infinity) < 60 * 60 * 24 * 31
        }
    }

    struct SpendPoint { let day: Date; let amount: Double }

    /// Spending per day of the month, from the 1st.
    var dailySpending: [Double] = []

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
        let id = UUID()
        let date: Date
        let title: String
        let detail: String
        let amount: Decimal?
        let symbol: String
    }

    /// Payments, reminders and warranty ends on one timeline, soonest first.
    var upcoming: [UpcomingEvent] {
        let fromPayments = payments.map {
            UpcomingEvent(
                date: $0.due, title: $0.title, detail: "Ödeme", amount: $0.amount, symbol: $0.symbol
            )
        }
        let fromReminders = reminders.map {
            UpcomingEvent(
                date: $0.due, title: $0.title, detail: $0.detail, amount: nil, symbol: $0.symbol)
        }
        return (fromPayments + fromReminders).sorted { $0.date < $1.date }.prefix(5).map { $0 }
    }

    struct Activity: Identifiable {
        let id = UUID()
        let member: Member
        let text: String
        let date: Date
    }

    var activity: [Activity] = []
    var cartCount: Int { shopping.filter(\.isInCart).count }
    /// The most recent income day on or before today: the current payday cycle starts here.
    var lastIncomeDate: Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let previous = incomes.compactMap { income -> Date? in
            guard let lastMonth = calendar.date(byAdding: .month, value: -1, to: today) else {
                return nil
            }
            let candidate = Self.nextOccurrence(
                of: income.day,
                after: calendar.date(byAdding: .day, value: -1, to: lastMonth) ?? lastMonth)
            let thisCycle = Self.nextOccurrence(of: income.day, after: candidate)
            return thisCycle <= today ? thisCycle : candidate
        }
        return previous.max() ?? today
    }

    /// Days until the next income of any adult; the payday cycle ends there.
    var remainingDays: Int { safeToSpend.days }

    /// The next date `day` falls on, clamped to short months and moved back to Friday when it is a
    /// weekend (Turkish banks pay on the previous working day).
    static func nextOccurrence(of day: Int, after date: Date = .now) -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: date)
        for monthOffset in 0...2 {
            guard let month = calendar.date(byAdding: .month, value: monthOffset, to: today),
                let range = calendar.range(of: .day, in: .month, for: month)
            else { continue }
            var parts = calendar.dateComponents([.year, .month], from: month)
            parts.day = min(day, range.count)
            guard var candidate = calendar.date(from: parts) else { continue }
            let weekday = calendar.component(.weekday, from: candidate)
            if weekday == 7 {
                candidate = calendar.date(byAdding: .day, value: -1, to: candidate) ?? candidate
            }
            if weekday == 1 {
                candidate = calendar.date(byAdding: .day, value: -2, to: candidate) ?? candidate
            }
            if candidate > today { return candidate }
        }
        return calendar.date(byAdding: .month, value: 1, to: today) ?? today
    }

    var safeToSpend: SafeToSpend {
        let calendar = Calendar.current
        let next =
            incomes
            .map { ($0, Self.nextOccurrence(of: $0.day)) }
            .min { $0.1 < $1.1 }
        let nextDate = next?.1 ?? Self.nextOccurrence(of: 1)
        let days = max(
            1,
            calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: nextDate).day
                ?? 1)

        var lines: [SafeToSpend.Line] = []
        for statement in statements where statement.due < nextDate {
            lines.append(.init(title: "\(statement.bank) ekstresi", amount: statement.amount))
        }
        let billsDue = subscriptions.filter { subscription in
            let due = Self.nextOccurrence(of: subscription.day)
            return due < nextDate
        }
        if !billsDue.isEmpty {
            lines.append(
                .init(
                    title: "\(billsDue.count) fatura ve abonelik",
                    amount: billsDue.reduce(0) { $0 + $1.amount }))
        }
        let goalShare = goals.reduce(Decimal(0)) { $0 + $1.monthlyNeeded }
        if goalShare > 0 {
            lines.append(.init(title: "Birikim hedefleri (bu ay)", amount: goalShare))
        }
        return SafeToSpend(
            cash: isFresh ? 0 : cashOnHand, deductions: isFresh ? [] : lines,
            buffer: isFresh ? 0 : safetyBuffer,
            nextIncome: next?.0, nextIncomeDate: nextDate, days: days)
    }

    /// Against the same days of last month, not the whole month (nil when there is no history).
    var changeFromSamePeriod: Double? {
        guard lastMonthSamePeriodSpent > 0 else { return nil }
        return NSDecimalNumber(
            decimal: (spentThisMonth - lastMonthSamePeriodSpent) / lastMonthSamePeriodSpent
        ).doubleValue
    }

    var adults: [Member] { members.filter(\.isAdult) }

    /// Each adult's share of shared spending under the household's split rule.
    func share(of member: Member) -> Double {
        let adults = adults
        guard adults.contains(member) else { return 0 }
        switch splitRule {
        case .equal:
            return 1 / Double(adults.count)
        case .byIncome:
            let total = incomes.filter { $0.member.isAdult }.reduce(Decimal(0)) { $0 + $1.amount }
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
        var net: Decimal { paid - owes }
    }

    /// Shared and partners-only spending this period: who paid what, who owes what.
    var balances: [Balance] {
        let shared = expenses.filter { $0.visibility != .personal }
        let total = shared.reduce(Decimal(0)) { $0 + $1.amount }
        return adults.map { member in
            let paid = shared.filter { $0.paidBy == member }.reduce(Decimal(0)) { $0 + $1.amount }
            let owes = total * Decimal(share(of: member))
            return Balance(member: member, paid: paid, owes: owes)
        }
    }

    /// "X, Y'ye ₺Z ödeyecek" for two adults; nil when even (within ₺1).
    var settlement: (from: Member, to: Member, amount: Decimal)? {
        let sorted = balances.sorted { $0.net < $1.net }
        guard let debtor = sorted.first, let creditor = sorted.last,
            debtor.member != creditor.member
        else { return nil }
        let amount = min(-debtor.net, creditor.net)
        guard amount >= 1 else { return nil }
        return (debtor.member, creditor.member, amount)
    }

    func isOnList(_ item: StockItem) -> Bool {
        shopping.contains { $0.linkedStockID == item.id && !$0.isInCart }
    }

    // MARK: Actions

    func addToList(_ item: StockItem) {
        guard !isOnList(item) else { return }
        shopping.append(
            ShoppingEntry(
                name: item.name, quantity: "1 \(item.unit)", category: "Stoktan", addedBy: me,
                linkedStockID: item.id))
    }

    func addToList(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        shopping.append(ShoppingEntry(name: trimmed, quantity: "", category: "Diğer", addedBy: me))
    }

    func toggleCart(_ entry: ShoppingEntry) {
        guard let index = shopping.firstIndex(where: { $0.id == entry.id }) else { return }
        shopping[index].isInCart.toggle()
    }

    func remove(_ entry: ShoppingEntry) {
        shopping.removeAll { $0.id == entry.id }
    }

    func adjust(_ item: StockItem, by delta: Int) {
        guard let index = stock.firstIndex(where: { $0.id == item.id }) else { return }
        stock[index].quantity = max(0, stock[index].quantity + delta)
    }

    /// Moves bought items into stock and records one shared expense.
    func finishShopping(addToStock: Set<ShoppingEntry.ID>, total: Decimal) {
        for entry in shopping where entry.isInCart && addToStock.contains(entry.id) {
            if let stockID = entry.linkedStockID,
                let index = stock.firstIndex(where: { $0.id == stockID })
            {
                stock[index].quantity += 1
            }
        }
        shopping.removeAll(where: \.isInCart)
        if total > 0 {
            expenses.insert(
                Expense(
                    title: "Market alışverişi", category: "Market", amount: total, date: .now,
                    paidBy: me, visibility: .household),
                at: 0)
            if let index = categories.firstIndex(where: { $0.name == "Market" }) {
                categories[index].spent += total
            }
        }
    }

    func addExpense(
        title: String, amount: Decimal, category: String, visibility: Visibility = .household,
        paidBy: Member? = nil, date: Date = .now
    ) {
        let expense = Expense(
            title: title, category: category, amount: amount, date: date, paidBy: paidBy ?? me,
            visibility: visibility)
        expenses.insert(expense, at: 0)
        lastAdded = expense
        lastAddedPlan = nil
        if visibility != .personal,
            let index = categories.firstIndex(where: { $0.name == category })
        {
            categories[index].spent += amount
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
            title: title, card: card, category: category, monthly: shares[1], paidCount: 1,
            totalCount: count)
        installments.append(plan)
        addExpense(
            title: title, amount: shares[0], category: category, visibility: visibility,
            paidBy: paidBy, date: date)
        lastAddedPlan = plan.id
    }

    /// Paying a card statement moves money; it is not a new expense (ADR-0009, AC-3).
    func markPaid(_ statement: CardStatement) {
        guard statements.contains(where: { $0.id == statement.id }) else { return }
        statements.removeAll { $0.id == statement.id }
        cashOnHand -= statement.amount
    }

    /// Takes one of the member's own shared records out of the shared budget.
    func makePersonal(_ expense: Expense) {
        guard expense.paidBy == me, expense.visibility != .personal,
            let index = expenses.firstIndex(where: { $0.id == expense.id })
        else { return }
        expenses[index].visibility = .personal
        if let category = categories.firstIndex(where: { $0.name == expense.category }) {
            categories[category].spent -= expense.amount
        }
    }
}
