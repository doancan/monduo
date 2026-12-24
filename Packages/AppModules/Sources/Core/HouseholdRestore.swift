import CryptoKit
import Foundation

extension HouseholdSnapshot {
    /// This household with the records of `backup` it does not have. Nothing that exists is changed
    /// or removed, so restoring is safe at any time and does nothing the second time.
    ///
    /// The backup may come from another household, e.g. after deleting the account and starting over.
    /// Its identifiers could still be in use there, so the records get new ones, derived from the old.
    ///
    /// An account comes back with the balance it had, counted from `day`. Records keep their link to
    /// an account that is still there, and to a returning one when they are older than its count;
    /// the others are already part of the balance and lose it.
    public func restoring(
        _ backup: HouseholdSnapshot, on day: CalendarDay = CalendarDay(.now)
    ) -> HouseholdSnapshot {
        let isSameHousehold = backup.household.id == household.id
        func newID(_ id: UUID) -> UUID { isSameHousehold ? id : id.derived(for: household.id) }
        let memberIDs = Set(members.map(\.userId))
        func member(_ id: UUID?) -> UUID? {
            guard let id else { return nil }
            if id == backup.me { return me }
            return memberIDs.contains(id) ? id : nil
        }

        var result = self
        var categoryIDs: [UUID: UUID] = [:]
        for var category in backup.categories {
            let existing = result.categories.first {
                $0.id == newID(category.id) || $0.name.searchKey == category.name.searchKey
            }
            categoryIDs[category.id] = existing?.id ?? newID(category.id)
            if let existing {
                // A new household starts with the usual categories, but without limits.
                if !isSameHousehold, existing.limitKurus == 0,
                    let index = result.categories.firstIndex(where: { $0.id == existing.id })
                {
                    result.categories[index].limitKurus = category.limitKurus
                }
                continue
            }
            category.id = newID(category.id)
            result.categories.append(category)
        }
        var stockIDs: [UUID: UUID] = [:]
        for var item in backup.stock {
            let existing = result.stock.first {
                $0.id == newID(item.id)
                    || ($0.name.searchKey == item.name.searchKey && $0.unit == item.unit)
            }
            stockIDs[item.id] = existing?.id ?? newID(item.id)
            guard existing == nil else { continue }
            item.id = newID(item.id)
            result.stock.append(item)
        }

        // Bought items are removed and paid statements are no longer returned. In the same
        // household they would come back as open ones.
        if !isSameHousehold {
            result.shopping.addMissing(backup.shopping, newID: newID) {
                $0.stockItemId = $0.stockItemId.flatMap { stockIDs[$0] }
                $0.createdBy = member($0.createdBy)
            }
            result.statements.addMissing(
                backup.statements.filter { $0.paidOn == nil }, newID: newID)
        }
        let standing = Set(accounts.map(\.id))
        result.accounts.addMissing(backup.accounts, newID: newID) {
            $0.openingKurus = $0.balanceKurus
            $0.openedOn = day
            $0.ownerId = member($0.ownerId)
        }
        result.belongings.addMissing(backup.belongings, newID: newID)
        result.installments.addMissing(backup.installments, newID: newID) {
            if !isSameHousehold { $0.createdAt = day.date() }
            $0.categoryId = $0.categoryId.flatMap { categoryIDs[$0] }
            $0.paidBy = member($0.paidBy)
            $0.ownerId = member($0.ownerId)
        }
        result.subscriptions.addMissing(backup.subscriptions, newID: newID)
        let bills = Set(result.subscriptions.map(\.id))
        let plans = Set(result.installments.map(\.id))
        let openings = Dictionary(
            result.accounts.map { ($0.id, $0.openedOn) }, uniquingKeysWith: { first, _ in first })
        let shared = Set(backup.accounts.filter { $0.visibility != .personal }.map(\.id))
        result.expenses.addMissing(backup.expenses, newID: newID) {
            // Nobody had joined this household back then, but they share what comes back.
            if !isSameHousehold { $0.createdAt = day.date() }
            // Read before the link goes: earlier versions kept no mark.
            if $0.fromSharedMoney == nil, let account = $0.accountId, shared.contains(account) {
                $0.fromSharedMoney = true
            }
            $0.categoryId = $0.categoryId.flatMap { categoryIDs[$0] }
            let spentOn = $0.spentOn
            $0.accountId = $0.accountId.map(newID).flatMap { id in
                guard let opened = openings[id] else { return nil }
                return (isSameHousehold && standing.contains(id)) || spentOn < opened ? id : nil
            }
            $0.subscriptionId = $0.subscriptionId.map(newID).flatMap {
                bills.contains($0) ? $0 : nil
            }
            $0.installmentPlanId = $0.installmentPlanId.map(newID).flatMap {
                plans.contains($0) ? $0 : nil
            }
            $0.paidBy = member($0.paidBy)
            $0.ownerId = member($0.ownerId)
        }
        result.goals.addMissing(backup.goals, newID: newID)
        // An income belongs to a member; without one it has no place here.
        result.incomes.addMissing(
            backup.incomes.filter { member($0.memberId) != nil }, newID: newID
        ) {
            $0.memberId = member($0.memberId) ?? me
        }
        // Who paid whom; without both of them it says nothing.
        result.settlements.addMissing(
            backup.settlements.filter {
                member($0.fromMember) != nil && member($0.toMember) != nil
            }, newID: newID
        ) {
            $0.fromMember = member($0.fromMember)
            $0.toMember = member($0.toMember)
        }
        if !isSameHousehold, var saved = backup.settings {
            // The accounts bring the money; as a total it would arrive a second time.
            if !backup.accounts.isEmpty { saved.cashKurus = settings?.cashKurus ?? 0 }
            result.settings = settings?.filled(from: saved) ?? saved
        }
        return result
    }

    /// How many records there are, to say what restoring brought back.
    public var recordCount: Int {
        let shared = shopping.count + stock.count + belongings.count + categories.count
        let payments = installments.count + subscriptions.count + statements.count
        return shared + payments + expenses.count + goals.count + incomes.count
            + accounts.count + settlements.count
    }
}

extension BudgetSettings {
    /// What a new household starts with; the same values as the defaults in the database.
    private static let initial = BudgetSettings(
        monthlyBudgetKurus: 0, cashKurus: 0, bufferKurus: 100_000, method: "payday",
        splitRule: "equal")

    /// Takes over the values nobody has changed here yet.
    fileprivate func filled(from saved: BudgetSettings) -> BudgetSettings {
        func value<Value: Equatable>(_ field: KeyPath<BudgetSettings, Value>) -> Value {
            self[keyPath: field] == Self.initial[keyPath: field]
                ? saved[keyPath: field] : self[keyPath: field]
        }
        return BudgetSettings(
            monthlyBudgetKurus: value(\.monthlyBudgetKurus), cashKurus: value(\.cashKurus),
            bufferKurus: value(\.bufferKurus), method: value(\.method),
            splitRule: value(\.splitRule))
    }
}

/// A record whose identifier can be replaced.
private protocol Restorable {
    var id: UUID { get set }
}
extension ShoppingRecord: Restorable {}
extension BelongingRecord: Restorable {}
extension InstallmentRecord: Restorable {}
extension ExpenseRecord: Restorable {}
extension SubscriptionRecord: Restorable {}
extension StatementRecord: Restorable {}
extension GoalRecord: Restorable {}
extension IncomeRecord: Restorable {}
extension AccountRecord: Restorable {}
extension SettlementRecord: Restorable {}

extension Array where Element: Restorable {
    fileprivate mutating func addMissing(
        _ records: [Element], newID: (UUID) -> UUID, adapt: (inout Element) -> Void = { _ in }
    ) {
        let existing = Set(map(\.id))
        for var record in records where !existing.contains(newID(record.id)) {
            record.id = newID(record.id)
            adapt(&record)
            append(record)
        }
    }
}

extension UUID {
    /// Always the same identifier for the same record in the same household.
    fileprivate func derived(for household: UUID) -> UUID {
        let digest = SHA256.hash(data: Data((household.uuidString + uuidString).utf8))
        var bytes = Array(digest.prefix(16))
        // Marks the value as a name-based identifier (RFC 9562, version 8).
        bytes[6] = bytes[6] & 0x0F | 0x80
        bytes[8] = bytes[8] & 0x3F | 0x80
        return bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }
}
