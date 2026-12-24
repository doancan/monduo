import Foundation

// The rows of a household. Ids come from the device, so a resent write is harmless.

/// Who can see a spending record (ADR-0009).
public enum RecordVisibility: String, Codable, Sendable {
    case household, partners, personal
}

/// A line of the shared shopping list.
public struct ShoppingRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var quantity: String?
    public var category: String
    public var stockItemId: UUID?
    public var inCartAt: Date?
    public var createdBy: UUID?
    public var createdAt: Date?

    public init(
        id: UUID, name: String, quantity: String? = nil, category: String, stockItemId: UUID? = nil,
        inCartAt: Date? = nil, createdBy: UUID? = nil, createdAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.quantity = quantity
        self.category = category
        self.stockItemId = stockItemId
        self.inCartAt = inCartAt
        self.createdBy = createdBy
        self.createdAt = createdAt
    }
}

/// A consumable that is counted. `quantity` only changes through movements.
public struct StockRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var unit: String
    public var minimum: Int
    public var place: String
    public var symbol: String
    public var quantity: Int

    public init(
        id: UUID, name: String, unit: String, minimum: Int, place: String, symbol: String,
        quantity: Int
    ) {
        self.id = id
        self.name = name
        self.unit = unit
        self.minimum = minimum
        self.place = place
        self.symbol = symbol
        self.quantity = quantity
    }
}

/// A thing the household keeps, and where it is.
public struct BelongingRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var room: String
    public var place: String
    public var purchasedOn: CalendarDay?
    public var priceKurus: Int?
    public var store: String
    public var warrantyEndsOn: CalendarDay?
    public var maintenance: String

    public init(
        id: UUID, name: String, symbol: String, room: String, place: String,
        purchasedOn: CalendarDay? = nil, priceKurus: Int? = nil, store: String,
        warrantyEndsOn: CalendarDay? = nil, maintenance: String
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.room = room
        self.place = place
        self.purchasedOn = purchasedOn
        self.priceKurus = priceKurus
        self.store = store
        self.warrantyEndsOn = warrantyEndsOn
        self.maintenance = maintenance
    }
}

/// A budget category with its monthly limit.
public struct CategoryRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var color: String
    public var limitKurus: Int

    public init(
        id: UUID, name: String, symbol: String, color: String, limitKurus: Int
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.color = color
        self.limitKurus = limitKurus
    }
}

/// One spending record; negative for a refund. A missing category means "other".
public struct ExpenseRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var categoryId: UUID?
    public var amountKurus: Int
    public var spentOn: CalendarDay
    public var visibility: RecordVisibility
    public var installmentPlanId: UUID?
    public var paidBy: UUID?
    public var ownerId: UUID?
    public var createdAt: Date?
    /// Missing when it did not come out of an account, e.g. by credit card.
    public var accountId: UUID?
    /// The bill this expense paid.
    public var subscriptionId: UUID?
    /// It was paid from a shared account, so nobody owes anybody for it, also after that account is
    /// deleted. Decided when it is paid; the server keeps it while the account stays the same.
    /// Missing in records of earlier versions.
    public var fromSharedMoney: Bool?

    public init(
        id: UUID, title: String, categoryId: UUID? = nil, amountKurus: Int, spentOn: CalendarDay,
        visibility: RecordVisibility, installmentPlanId: UUID? = nil, paidBy: UUID? = nil,
        ownerId: UUID? = nil, createdAt: Date? = nil, accountId: UUID? = nil,
        subscriptionId: UUID? = nil, fromSharedMoney: Bool? = nil
    ) {
        self.id = id
        self.title = title
        self.categoryId = categoryId
        self.amountKurus = amountKurus
        self.spentOn = spentOn
        self.visibility = visibility
        self.installmentPlanId = installmentPlanId
        self.paidBy = paidBy
        self.ownerId = ownerId
        self.createdAt = createdAt
        self.accountId = accountId
        self.subscriptionId = subscriptionId
        self.fromSharedMoney = fromSharedMoney
    }
}

/// A purchase paid in monthly shares. The first share is an expense of its own.
public struct InstallmentRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var card: String
    public var categoryId: UUID?
    public var monthlyKurus: Int
    public var totalCount: Int
    public var startedOn: CalendarDay
    public var visibility: RecordVisibility
    public var paidBy: UUID?
    public var ownerId: UUID?
    /// Missing in caches and backups of earlier versions.
    public var createdAt: Date?

    public init(
        id: UUID, title: String, card: String, categoryId: UUID? = nil, monthlyKurus: Int,
        totalCount: Int, startedOn: CalendarDay, visibility: RecordVisibility, paidBy: UUID? = nil,
        ownerId: UUID? = nil, createdAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.card = card
        self.categoryId = categoryId
        self.monthlyKurus = monthlyKurus
        self.totalCount = totalCount
        self.startedOn = startedOn
        self.visibility = visibility
        self.paidBy = paidBy
        self.ownerId = ownerId
        self.createdAt = createdAt
    }
}

/// A bill or subscription that comes back every month.
public struct SubscriptionRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var amountKurus: Int
    public var day: Int
    public var symbol: String
    public var startedOn: CalendarDay
    public var lastPaidOn: CalendarDay?
    /// 1…12 for a bill that comes once a year.
    public var month: Int?

    public init(
        id: UUID, name: String, amountKurus: Int, day: Int, symbol: String, startedOn: CalendarDay,
        lastPaidOn: CalendarDay? = nil, month: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.amountKurus = amountKurus
        self.day = day
        self.symbol = symbol
        self.startedOn = startedOn
        self.lastPaidOn = lastPaidOn
        self.month = month
    }
}

/// A card statement. The paid ones arrive as `paid_statements`, apart from those waiting.
public struct StatementRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var bank: String
    public var amountKurus: Int
    public var dueOn: CalendarDay
    public var paidOn: CalendarDay?
    public var paidAccountId: UUID?

    public init(
        id: UUID, bank: String, amountKurus: Int, dueOn: CalendarDay, paidOn: CalendarDay? = nil,
        paidAccountId: UUID? = nil
    ) {
        self.id = id
        self.bank = bank
        self.amountKurus = amountKurus
        self.dueOn = dueOn
        self.paidOn = paidOn
        self.paidAccountId = paidAccountId
    }
}

/// A shared savings goal.
public struct GoalRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var savedKurus: Int
    public var targetKurus: Int
    public var deadline: CalendarDay

    public init(
        id: UUID, name: String, symbol: String, savedKurus: Int, targetKurus: Int,
        deadline: CalendarDay
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.savedKurus = savedKurus
        self.targetKurus = targetKurus
        self.deadline = deadline
    }
}

/// A member's regular income.
public struct IncomeRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var memberId: UUID
    public var title: String
    public var amountKurus: Int
    public var day: Int

    public init(
        id: UUID, memberId: UUID, title: String, amountKurus: Int, day: Int
    ) {
        self.id = id
        self.memberId = memberId
        self.title = title
        self.amountKurus = amountKurus
        self.day = day
    }
}

public enum AccountKind: String, Codable, Sendable, CaseIterable {
    case bank, cash, savings
}

/// Where the household keeps money. The balance follows from the movements (ADR-0013).
public struct AccountRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var kind: AccountKind
    /// The balance before the movements of `openedOn`.
    public var openingKurus: Int
    public var openedOn: CalendarDay
    public var visibility: RecordVisibility
    public var ownerId: UUID?
    /// Computed by the server and never sent. It includes what is missing from the snapshot, such as
    /// old spending and the personal spending of others.
    public var balanceKurus: Int
    /// What the server counted per day lately, including what the snapshot does not show. Never sent.
    public var countedDays: [DayTotal]?

    public init(
        id: UUID, name: String, kind: AccountKind, openingKurus: Int, openedOn: CalendarDay,
        visibility: RecordVisibility = .household, ownerId: UUID? = nil, balanceKurus: Int,
        countedDays: [DayTotal]? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.openingKurus = openingKurus
        self.openedOn = openedOn
        self.visibility = visibility
        self.ownerId = ownerId
        self.balanceKurus = balanceKurus
        self.countedDays = countedDays
    }
}

/// The net of one day's movements of an account.
public struct DayTotal: Codable, Equatable, Sendable {
    public var day: CalendarDay
    public var kurus: Int

    public init(day: CalendarDay, kurus: Int) {
        self.day = day
        self.kurus = kurus
    }
}

/// Money one member paid another to even out shared spending. Not spending.
public struct SettlementRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    /// Missing once that member has left.
    public var fromMember: UUID?
    public var toMember: UUID?
    public var amountKurus: Int
    public var paidOn: CalendarDay

    public init(
        id: UUID, fromMember: UUID?, toMember: UUID?, amountKurus: Int, paidOn: CalendarDay
    ) {
        self.id = id
        self.fromMember = fromMember
        self.toMember = toMember
        self.amountKurus = amountKurus
        self.paidOn = paidOn
    }
}

/// Money moved between two accounts: neither spending nor income. A side is missing when that
/// account was deleted.
public struct TransferRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var fromAccountId: UUID?
    public var toAccountId: UUID?
    public var amountKurus: Int
    public var movedOn: CalendarDay

    public init(
        id: UUID, fromAccountId: UUID?, toAccountId: UUID?, amountKurus: Int, movedOn: CalendarDay
    ) {
        self.id = id
        self.fromAccountId = fromAccountId
        self.toAccountId = toAccountId
        self.amountKurus = amountKurus
        self.movedOn = movedOn
    }
}

/// Budget choices of the household.
public struct BudgetSettings: Codable, Equatable, Sendable {
    public var monthlyBudgetKurus: Int
    /// The money in the accounts as version 1.0 knows it. Written only by that version.
    public var cashKurus: Int
    public var bufferKurus: Int
    public var method: String
    public var splitRule: String

    public init(
        monthlyBudgetKurus: Int, cashKurus: Int, bufferKurus: Int, method: String, splitRule: String
    ) {
        self.monthlyBudgetKurus = monthlyBudgetKurus
        self.cashKurus = cashKurus
        self.bufferKurus = bufferKurus
        self.method = method
        self.splitRule = splitRule
    }
}

/// The budget choices that changed. The others are left out, so that two members changing
/// different ones do not undo each other.
public struct BudgetSettingsChange: Codable, Equatable, Sendable {
    public var monthlyBudgetKurus: Int?
    public var cashKurus: Int?
    public var bufferKurus: Int?
    public var method: String?
    public var splitRule: String?

    public init(from old: BudgetSettings?, to new: BudgetSettings) {
        func changed<Value: Equatable>(_ field: KeyPath<BudgetSettings, Value>) -> Value? {
            old?[keyPath: field] == new[keyPath: field] ? nil : new[keyPath: field]
        }
        monthlyBudgetKurus = changed(\.monthlyBudgetKurus)
        cashKurus = changed(\.cashKurus)
        bufferKurus = changed(\.bufferKurus)
        method = changed(\.method)
        splitRule = changed(\.splitRule)
    }
}
