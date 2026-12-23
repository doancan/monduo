import CryptoKit
import Foundation

extension HouseholdSnapshot {
    /// This household with the records of `backup` it does not have. Nothing that exists is changed
    /// or removed, so restoring is safe at any time and does nothing the second time.
    ///
    /// The backup may come from another household, e.g. after deleting the account and starting over.
    /// Its identifiers could still be in use there, so the records get new ones, derived from the old.
    public func restoring(_ backup: HouseholdSnapshot) -> HouseholdSnapshot {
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
            guard existing == nil else { continue }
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

        result.shopping.addMissing(backup.shopping, newID: newID) {
            $0.stockItemId = $0.stockItemId.flatMap { stockIDs[$0] }
            $0.createdBy = member($0.createdBy)
        }
        result.belongings.addMissing(backup.belongings, newID: newID)
        result.installments.addMissing(backup.installments, newID: newID) {
            $0.categoryId = $0.categoryId.flatMap { categoryIDs[$0] }
            $0.paidBy = member($0.paidBy)
            $0.ownerId = member($0.ownerId)
        }
        let plans = Set(result.installments.map(\.id))
        result.expenses.addMissing(backup.expenses, newID: newID) {
            $0.categoryId = $0.categoryId.flatMap { categoryIDs[$0] }
            $0.installmentPlanId = $0.installmentPlanId.map(newID).flatMap {
                plans.contains($0) ? $0 : nil
            }
            $0.paidBy = member($0.paidBy)
            $0.ownerId = member($0.ownerId)
        }
        result.subscriptions.addMissing(backup.subscriptions, newID: newID)
        result.statements.addMissing(backup.statements, newID: newID)
        result.goals.addMissing(backup.goals, newID: newID)
        // An income belongs to a member; without one it has no place here.
        result.incomes.addMissing(
            backup.incomes.filter { member($0.memberId) != nil }, newID: newID
        ) {
            $0.memberId = member($0.memberId) ?? me
        }
        if let saved = backup.settings {
            // Only the amounts nobody has entered yet.
            var settings = settings ?? saved
            if settings.monthlyBudgetKurus == 0 {
                settings.monthlyBudgetKurus = saved.monthlyBudgetKurus
            }
            if settings.cashKurus == 0 { settings.cashKurus = saved.cashKurus }
            result.settings = settings
        }
        return result
    }

    /// How many records there are, to say what restoring brought back.
    public var recordCount: Int {
        let shared = shopping.count + stock.count + belongings.count + categories.count
        let payments = installments.count + subscriptions.count + statements.count
        return shared + payments + expenses.count + goals.count + incomes.count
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
