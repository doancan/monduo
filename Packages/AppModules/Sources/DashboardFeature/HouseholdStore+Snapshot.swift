import Core
import Foundation
import SwiftUI

extension HouseholdStore {
    convenience init(_ snapshot: HouseholdSnapshot) {
        self.init(householdName: "", members: [Member(name: "", role: "", color: .gray)])
        load(snapshot)
    }

    /// Puts the server's version in place. Lists that did not change are left alone, so the screens
    /// showing them are not drawn again.
    func load(_ snapshot: HouseholdSnapshot, calendar: Calendar = CalendarDay.calendar) {
        isLoading = true
        dayCalendar = calendar
        defer {
            isLoading = false
            recalculate()
        }
        func put<Value: Equatable>(
            _ value: Value, _ path: ReferenceWritableKeyPath<HouseholdStore, Value>
        ) {
            if self[keyPath: path] != value { self[keyPath: path] = value }
        }

        let everyone = Self.members(of: snapshot)
        let byID = Dictionary(everyone.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func member(_ id: UUID?) -> Member { id.flatMap { byID[$0] } ?? .former }
        let categoryNames = Dictionary(
            snapshot.categories.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        func category(_ id: UUID?) -> String { id.flatMap { categoryNames[$0] } ?? "Diğer" }

        put(snapshot.household.id, \.householdID)
        put(snapshot.household.name, \.householdName)
        put(everyone, \.members)
        put(
            snapshot.shopping.map {
                ShoppingEntry(
                    id: $0.id, name: $0.name, quantity: $0.quantity ?? "",
                    category: Aisle(rawValue: $0.category)?.title ?? Aisle.other.title,
                    addedBy: member($0.createdBy), isInCart: $0.inCartAt != nil,
                    linkedStockID: $0.stockItemId, inCartAt: $0.inCartAt,
                    createdAt: $0.createdAt ?? .now)
            }, \.shopping)
        put(
            snapshot.stock.map {
                StockItem(
                    id: $0.id, name: $0.name, quantity: $0.quantity, unit: $0.unit,
                    minimum: $0.minimum, place: $0.place, symbol: $0.symbol)
            }, \.stock)
        put(
            snapshot.belongings.map {
                Belonging(
                    id: $0.id, name: $0.name, symbol: $0.symbol, room: $0.room,
                    path: [$0.room]
                        + $0.place.components(separatedBy: " › ").filter { !$0.isEmpty },
                    purchased: $0.purchasedOn?.date(calendar: calendar),
                    price: Decimal(kurus: $0.priceKurus ?? 0),
                    store: $0.store, warrantyEnds: $0.warrantyEndsOn?.date(calendar: calendar),
                    documents: [],
                    maintenance: $0.maintenance.isEmpty ? nil : $0.maintenance)
            }, \.belongings)
        put(
            snapshot.categories.map { record in
                BudgetCategory(
                    id: record.id, name: record.name, symbol: record.symbol,
                    color: Color(hex: record.color),
                    // Kept until the recalculation, so an unchanged list stays equal.
                    spent: categories.first { $0.id == record.id }?.spent ?? 0,
                    limit: Decimal(kurus: record.limitKurus))
            }, \.categories)
        put(
            snapshot.installments.map {
                Installment(
                    id: $0.id, title: $0.title, card: $0.card, category: category($0.categoryId),
                    monthly: Decimal(kurus: $0.monthlyKurus), totalCount: $0.totalCount,
                    startedOn: $0.startedOn.date(calendar: calendar),
                    visibility: Visibility($0.visibility),
                    paidBy: member($0.paidBy), ownerID: $0.ownerId, createdAt: $0.createdAt)
            }, \.installments)
        let shared = Set(snapshot.accounts.filter { $0.visibility != .personal }.map(\.id))
        put(
            snapshot.expenses.map {
                Expense(
                    id: $0.id, title: $0.title, category: category($0.categoryId),
                    amount: Decimal(kurus: $0.amountKurus),
                    date: $0.spentOn.date(calendar: calendar),
                    paidBy: member($0.paidBy), visibility: Visibility($0.visibility),
                    planID: $0.installmentPlanId, ownerID: $0.ownerId,
                    createdAt: $0.createdAt ?? $0.spentOn.date(calendar: calendar),
                    accountID: $0.accountId, subscriptionID: $0.subscriptionId,
                    isSharedMoney: $0.fromSharedMoney
                        ?? $0.accountId.map(shared.contains) ?? false)
            }, \.expenses)
        put(
            snapshot.subscriptions.map {
                Subscription(
                    id: $0.id, name: $0.name, amount: Decimal(kurus: $0.amountKurus), day: $0.day,
                    symbol: $0.symbol, since: $0.startedOn.date(calendar: calendar),
                    lastPaid: $0.lastPaidOn?.date(calendar: calendar), month: $0.month)
            }, \.subscriptions)
        put(
            snapshot.statements.filter { $0.paidOn == nil }.map {
                CardStatement(
                    id: $0.id, bank: $0.bank, amount: Decimal(kurus: $0.amountKurus),
                    due: $0.dueOn.date(calendar: calendar))
            }, \.statements)
        paidStatements = snapshot.statements.filter { $0.paidOn != nil }
        put(
            snapshot.goals.map {
                SavingsGoal(
                    id: $0.id, name: $0.name, symbol: $0.symbol,
                    saved: Decimal(kurus: $0.savedKurus),
                    target: Decimal(kurus: $0.targetKurus),
                    deadline: $0.deadline.date(calendar: calendar))
            }, \.goals)
        put(
            snapshot.incomes.map {
                IncomeSource(
                    id: $0.id, member: member($0.memberId), title: $0.title,
                    amount: Decimal(kurus: $0.amountKurus), day: $0.day)
            }, \.incomes)
        put(
            snapshot.transfers.map {
                AccountTransfer(
                    id: $0.id, from: $0.fromAccountId, to: $0.toAccountId,
                    amount: Decimal(kurus: $0.amountKurus),
                    date: $0.movedOn.date(calendar: calendar))
            }, \.transfers)
        put(
            snapshot.accounts.map { record in
                Account(
                    id: record.id, name: record.name, kind: record.kind,
                    opening: Decimal(kurus: record.openingKurus),
                    openedOn: record.openedOn.date(calendar: calendar),
                    isPersonal: record.visibility == .personal, ownerID: record.ownerId,
                    // Kept until the balances are adopted, so an unchanged list stays equal.
                    unseen: account(record.id)?.unseen ?? 0,
                    unseenDays: account(record.id)?.unseenDays ?? [:],
                    balance: Decimal(kurus: record.balanceKurus))
            }, \.accounts)
        adoptBalances()
        for record in snapshot.accounts {
            adoptCountedDays(record.countedDays ?? [], of: record.id)
        }
        put(
            snapshot.settlements.map {
                SettlementPayment(
                    id: $0.id, from: member($0.fromMember), to: member($0.toMember),
                    amount: Decimal(kurus: $0.amountKurus),
                    date: $0.paidOn.date(calendar: calendar))
            }, \.settlementPayments)
        if let settings = snapshot.settings {
            put(Decimal(kurus: settings.monthlyBudgetKurus), \.monthlyBudget)
            put(Decimal(kurus: settings.cashKurus), \.cashFromFirstVersion)
            put(Decimal(kurus: settings.bufferKurus), \.safetyBuffer)
            put(BudgetMethod(key: settings.method), \.budgetMethod)
            put(settings.splitRule == "byIncome" ? .byIncome : .equal, \.splitRule)
        }
    }

    /// Keeps every record on its day after the phone moved to another time zone.
    func follow(_ calendar: Calendar = CalendarDay.calendar) {
        guard !isSample, calendar.timeZone != dayCalendar.timeZone else { return }
        load(snapshot, calendar: calendar)
    }

    /// The records as the server stores them. Two snapshots of an unchanged store are equal, which
    /// is what makes comparing them a reliable way to find what to send.
    var snapshot: HouseholdSnapshot {
        let categoryIDs = Dictionary(
            categories.map { ($0.name, $0.id) }, uniquingKeysWith: { first, _ in first })
        func id(_ member: Member?) -> UUID? {
            member.flatMap { member in members.contains { $0.id == member.id } ? member.id : nil }
        }
        return HouseholdSnapshot(
            me: me.id, household: .init(id: householdID, name: householdName),
            members: members.sorted { $0.order < $1.order }.map {
                .init(
                    userId: $0.id, role: HouseholdRole(title: $0.role),
                    displayName: $0.name == Self.unnamed ? nil : $0.name, joinedAt: $0.joinedAt)
            },
            shopping: shopping.map {
                ShoppingRecord(
                    id: $0.id, name: $0.name, quantity: $0.quantity.isEmpty ? nil : $0.quantity,
                    category: Aisle(title: $0.category).rawValue, stockItemId: $0.linkedStockID,
                    inCartAt: $0.inCartAt, createdBy: id($0.addedBy), createdAt: $0.createdAt)
            },
            stock: stock.map {
                StockRecord(
                    id: $0.id, name: $0.name, unit: $0.unit, minimum: $0.minimum, place: $0.place,
                    symbol: $0.symbol, quantity: $0.quantity)
            },
            belongings: belongings.map {
                BelongingRecord(
                    id: $0.id, name: $0.name, symbol: $0.symbol, room: $0.room,
                    place: $0.path.dropFirst().joined(separator: " › "),
                    purchasedOn: $0.purchased.map { CalendarDay($0, calendar: dayCalendar) },
                    priceKurus: $0.price > 0 ? $0.price.kurus : nil, store: $0.store,
                    warrantyEndsOn: $0.warrantyEnds.map { CalendarDay($0, calendar: dayCalendar) },
                    maintenance: $0.maintenance ?? "")
            },
            settings: BudgetSettings(
                monthlyBudgetKurus: monthlyBudget.kurus, cashKurus: cashFromFirstVersion.kurus,
                bufferKurus: safetyBuffer.kurus, method: budgetMethod.key,
                splitRule: splitRule == .byIncome ? "byIncome" : "equal"),
            categories: categories.map {
                CategoryRecord(
                    id: $0.id, name: $0.name, symbol: $0.symbol, color: $0.color.hex,
                    limitKurus: $0.limit.kurus)
            },
            expenses: expenses.map {
                ExpenseRecord(
                    id: $0.id, title: $0.title, categoryId: categoryIDs[$0.category],
                    amountKurus: $0.amount.kurus,
                    spentOn: CalendarDay($0.date, calendar: dayCalendar),
                    visibility: $0.visibility.record, installmentPlanId: $0.planID,
                    paidBy: id($0.paidBy), ownerId: $0.ownerID, createdAt: $0.createdAt,
                    accountId: $0.accountID, subscriptionId: $0.subscriptionID,
                    fromSharedMoney: $0.isSharedMoney)
            },
            installments: installments.map {
                InstallmentRecord(
                    id: $0.id, title: $0.title, card: $0.card,
                    categoryId: categoryIDs[$0.category], monthlyKurus: $0.monthly.kurus,
                    totalCount: $0.totalCount,
                    startedOn: CalendarDay($0.startedOn, calendar: dayCalendar),
                    visibility: $0.visibility.record, paidBy: id($0.paidBy), ownerId: $0.ownerID,
                    createdAt: $0.createdAt)
            },
            subscriptions: subscriptions.map {
                SubscriptionRecord(
                    id: $0.id, name: $0.name, amountKurus: $0.amount.kurus, day: $0.day,
                    symbol: $0.symbol, startedOn: CalendarDay($0.since, calendar: dayCalendar),
                    lastPaidOn: $0.lastPaid.map { CalendarDay($0, calendar: dayCalendar) },
                    month: $0.month)
            },
            statements: statements.map {
                StatementRecord(
                    id: $0.id, bank: $0.bank, amountKurus: $0.amount.kurus,
                    dueOn: CalendarDay($0.due, calendar: dayCalendar))
            } + paidStatements,
            goals: goals.map {
                GoalRecord(
                    id: $0.id, name: $0.name, symbol: $0.symbol, savedKurus: $0.saved.kurus,
                    targetKurus: $0.target.kurus,
                    deadline: CalendarDay($0.deadline, calendar: dayCalendar))
            },
            incomes: incomes.map {
                IncomeRecord(
                    id: $0.id, memberId: $0.member.id, title: $0.title,
                    amountKurus: $0.amount.kurus, day: $0.day)
            },
            accounts: accounts.map {
                AccountRecord(
                    id: $0.id, name: $0.name, kind: $0.kind, openingKurus: $0.opening.kurus,
                    openedOn: CalendarDay($0.openedOn, calendar: dayCalendar),
                    visibility: $0.isPersonal ? .personal : .household, ownerId: $0.ownerID,
                    balanceKurus: $0.balance.kurus, countedDays: countedDays(of: $0))
            },
            transfers: transfers.map {
                TransferRecord(
                    id: $0.id, fromAccountId: $0.from, toAccountId: $0.to,
                    amountKurus: $0.amount.kurus,
                    movedOn: CalendarDay($0.date, calendar: dayCalendar))
            },
            settlements: settlementPayments.map {
                SettlementRecord(
                    id: $0.id, fromMember: id($0.from), toMember: id($0.to),
                    amountKurus: $0.amount.kurus,
                    paidOn: CalendarDay($0.date, calendar: dayCalendar))
            })
    }

    /// Shown for a member who has not entered a name.
    static let unnamed = String(localized: "Üye")

    private static let memberColors: [Color] = [
        .indigo, Color(red: 0.70, green: 0.33, blue: 0.10),
        Color(red: 0.08, green: 0.45, blue: 0.47), Color(red: 0.52, green: 0.33, blue: 0.75),
        Color(red: 0.16, green: 0.44, blue: 0.74), Color(red: 0.50, green: 0.40, blue: 0.30),
    ]

    /// The signed-in member first. Colours follow the order of joining, so everybody sees the same.
    private static func members(of snapshot: HouseholdSnapshot) -> [Member] {
        let everyone = snapshot.members.enumerated().map { index, record in
            Member(
                id: record.userId, name: record.displayName ?? unnamed, role: record.role.title,
                color: memberColors[index % memberColors.count], order: index,
                joinedAt: record.joinedAt)
        }
        let mine = everyone.filter { $0.id == snapshot.me }
        return mine + everyone.filter { $0.id != snapshot.me }
    }

    /// Changes the signed-in member's name everywhere it is shown.
    func rename(to name: String) {
        let name = name.fitted(40)
        guard !name.isEmpty else { return }
        var renamed = snapshot
        guard let index = renamed.members.firstIndex(where: { $0.userId == renamed.me }) else {
            return
        }
        guard renamed.members[index].displayName != name else { return }
        renamed.members[index].displayName = name
        load(renamed)
    }
}

/// The sections of the shopping list, in the order of a walk through the store.
enum Aisle: String, CaseIterable {
    case produce, dairy, bakery, pantry, cleaning, personalCare, other

    var title: String {
        switch self {
        case .produce: String(localized: "Manav")
        case .dairy: String(localized: "Süt ve kahvaltı")
        case .bakery: String(localized: "Fırın")
        case .pantry: String(localized: "Temel gıda")
        case .cleaning: String(localized: "Temizlik")
        case .personalCare: String(localized: "Kişisel bakım")
        case .other: String(localized: "Diğer")
        }
    }

    init(title: String) {
        self = Self.allCases.first { $0.title == title } ?? .other
    }
}

extension HouseholdRole {
    var title: String {
        switch self {
        case .owner: String(localized: "Sahip")
        case .admin: String(localized: "Yönetici")
        case .member: String(localized: "Üye")
        }
    }

    init(title: String) {
        self = Self.allCases.first { $0.title == title } ?? .member
    }
}

extension Visibility {
    init(_ record: RecordVisibility) {
        switch record {
        case .household: self = .household
        case .partners: self = .partners
        case .personal: self = .personal
        }
    }

    var record: RecordVisibility {
        switch self {
        case .household: .household
        case .partners: .partners
        case .personal: .personal
        }
    }
}

extension BudgetMethod {
    var key: String {
        switch self {
        case .payday: "payday"
        case .monthly: "monthly"
        case .envelope: "envelope"
        case .zeroBased: "zeroBased"
        }
    }

    init(key: String) {
        self = Self.allCases.first { $0.key == key } ?? .payday
    }
}

extension Decimal {
    init(kurus: Int) {
        // Shifting the point, not dividing: every amount of every record goes through here each
        // time the household is put in place.
        self.init(
            sign: kurus < 0 ? .minus : .plus, exponent: -2,
            significand: Decimal(kurus.magnitude))
    }

    /// Whole kuruş, within what a household could ever enter.
    /// The largest amount that can be saved: ₺999.999.999,99.
    nonisolated static let largestAmount = Decimal(99_999_999_999) / 100

    var kurus: Int {
        var scaled = self * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        let limit = Self.largestAmount * 100
        return NSDecimalNumber(decimal: Swift.min(limit, Swift.max(-limit, rounded))).intValue
    }
}

extension String {
    /// Trimmed and cut to the length the server accepts, counted as the server counts.
    func fitted(_ limit: Int) -> String {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.unicodeScalars.count > limit else { return trimmed }
        return String(String.UnicodeScalarView(trimmed.unicodeScalars.prefix(limit)))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension Color {
    /// `#RRGGBB`; grey for anything else.
    init(hex: String) {
        guard hex.count == 7, let value = Int(hex.dropFirst(), radix: 16) else {
            self = .gray
            return
        }
        self.init(
            red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255)
    }

    var hex: String {
        let color = resolve(in: EnvironmentValues())
        func pair(_ value: Float) -> String {
            let digits = String(Int((min(1, max(0, value)) * 255).rounded()), radix: 16)
            return digits.count == 1 ? "0\(digits)" : digits
        }
        return "#\(pair(color.red))\(pair(color.green))\(pair(color.blue))".uppercased()
    }
}
