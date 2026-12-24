import Foundation

/// One write to the household's data. Every case can be sent twice without harm, so an unanswered
/// request is simply repeated.
public enum HouseholdChange: Codable, Equatable, Sendable {
    public enum Table: String, Codable, Sendable {
        case shopping, stock, belongings, categories, expenses, installments, subscriptions,
            statements, goals, incomes, accounts, transfers, settlements
    }

    /// The signed-in member's own name.
    case rename(String)
    case saveSettings(BudgetSettingsChange)
    case saveCategory(CategoryRecord)
    case saveStock(StockRecord)
    case saveBelonging(BelongingRecord)
    case saveSubscription(SubscriptionRecord)
    case saveStatement(StatementRecord)
    /// Kept apart from saving: somebody editing the statement must not open it again.
    case payStatement(UUID, on: CalendarDay, from: UUID? = nil)
    /// Takes a payment back.
    case reopenStatement(UUID)
    case saveSettlement(SettlementRecord)
    case saveGoal(GoalRecord)
    case saveIncome(IncomeRecord)
    case saveAccount(AccountRecord)
    case saveTransfer(TransferRecord)
    case saveInstallment(InstallmentRecord)
    case saveExpense(ExpenseRecord)
    case addToList(ShoppingRecord)
    /// Kept apart from adding and from the cart: a correction must not undo either.
    case editListItem(UUID, name: String, quantity: String?, category: String)
    case setInCart(UUID, at: Date?)
    /// A change of quantity, never a new total: two people using something at once both count.
    case moveStock(id: UUID, item: UUID, delta: Int)
    case delete(Table, UUID)
}

extension HouseholdChange {
    /// The same record with fewer links, for when the server refuses it because something it refers
    /// to is gone: losing the category is better than losing the expense.
    public var withFewerLinks: [HouseholdChange] {
        switch self {
        case .saveExpense(var record):
            var unbilled: [HouseholdChange] = []
            if record.subscriptionId != nil {
                var withoutBill = record
                withoutBill.subscriptionId = nil
                unbilled = [.saveExpense(withoutBill)]
            }
            var withoutAccount = record
            withoutAccount.accountId = nil
            record.categoryId = nil
            let uncategorized = record
            record.accountId = nil
            record.paidBy = nil
            record.installmentPlanId = nil
            record.subscriptionId = nil
            return unbilled + [
                .saveExpense(uncategorized), .saveExpense(withoutAccount), .saveExpense(record),
            ]
        case .payStatement(let id, let day, .some):
            return [.payStatement(id, on: day)]
        case .saveTransfer(let record):
            var (withoutSource, withoutTarget) = (record, record)
            withoutSource.fromAccountId = nil
            withoutTarget.toAccountId = nil
            return [.saveTransfer(withoutSource), .saveTransfer(withoutTarget)]
        case .saveInstallment(var record):
            record.categoryId = nil
            let uncategorized = record
            record.paidBy = nil
            return [.saveInstallment(uncategorized), .saveInstallment(record)]
        case .addToList(var record):
            record.stockItemId = nil
            return [.addToList(record)]
        default:
            return []
        }
    }
}

extension HouseholdChange {
    /// The same change with other products and categories in place of the given ones. Nil when
    /// nothing is left to do: the record that takes over keeps its own details and is not deleted.
    public func redirecting(_ twins: [UUID: UUID]) -> HouseholdChange? {
        switch self {
        case .saveStock(let record) where twins[record.id] != nil:
            return nil
        case .delete(.stock, let id) where twins[id] != nil:
            return nil
        case .saveCategory(let record) where twins[record.id] != nil:
            return nil
        case .delete(.categories, let id) where twins[id] != nil:
            return nil
        case .saveExpense(var record):
            record.categoryId = record.categoryId.map { twins[$0] ?? $0 }
            return .saveExpense(record)
        case .saveInstallment(var record):
            record.categoryId = record.categoryId.map { twins[$0] ?? $0 }
            return .saveInstallment(record)
        case .moveStock(let id, let item, let delta):
            return .moveStock(id: id, item: twins[item] ?? item, delta: delta)
        case .addToList(var record):
            record.stockItemId = record.stockItemId.map { twins[$0] ?? $0 }
            return .addToList(record)
        default:
            return self
        }
    }
}

extension HouseholdSnapshot {
    /// The writes that turn `old` into this snapshot, ordered so that a record exists before
    /// another one refers to it.
    public func changes(from old: HouseholdSnapshot) -> [HouseholdChange] {
        var changes: [HouseholdChange] = []

        func name(in snapshot: HouseholdSnapshot) -> String? {
            snapshot.members.first { $0.userId == snapshot.me }?.displayName
        }
        if let mine = name(in: self), mine != name(in: old) { changes.append(.rename(mine)) }
        if let settings, settings != old.settings {
            changes.append(.saveSettings(BudgetSettingsChange(from: old.settings, to: settings)))
        }

        changes += Self.saved(categories, old.categories).map(HouseholdChange.saveCategory)
        changes += Self.saved(accounts.map(\.uncounted), old.accounts.map(\.uncounted))
            .map(HouseholdChange.saveAccount)
        changes += Self.saved(stock.map(\.uncounted), old.stock.map(\.uncounted))
            .map(HouseholdChange.saveStock)
        changes += Self.saved(belongings, old.belongings).map(HouseholdChange.saveBelonging)
        changes += Self.saved(subscriptions, old.subscriptions)
            .map(HouseholdChange.saveSubscription)
        changes += Self.saved(statements.map(\.unpaid), old.statements.map(\.unpaid))
            .map(HouseholdChange.saveStatement)
        // Open again, or open and unknown here: a refresh may have dropped the paid one.
        let openBefore = Set(old.statements.filter { $0.paidOn == nil }.map(\.id))
        changes += statements.filter { $0.paidOn == nil && !openBefore.contains($0.id) }
            .map { .reopenStatement($0.id) }

        // The server clears the links to a deleted account itself; rewriting the records for that
        // alone could undo what another member changed in them.
        let gone = Set(old.accounts.map(\.id)).subtracting(accounts.map(\.id))
        func kept(_ account: UUID?) -> UUID? { account.flatMap { gone.contains($0) ? nil : $0 } }

        changes += Self.saved(
            statements,
            old.statements.map {
                var copy = $0
                copy.paidAccountId = kept(copy.paidAccountId)
                return copy
            }
        ).compactMap { statement in
            statement.paidOn.map {
                .payStatement(statement.id, on: $0, from: statement.paidAccountId)
            }
        }
        changes += Self.saved(goals, old.goals).map(HouseholdChange.saveGoal)
        changes += Self.saved(incomes, old.incomes).map(HouseholdChange.saveIncome)
        changes += Self.saved(installments, old.installments)
            .map(HouseholdChange.saveInstallment)
        let edited = Set(
            Self.saved(
                expenses.map(\.withoutMark),
                old.expenses.map {
                    var copy = $0.withoutMark
                    copy.accountId = kept(copy.accountId)
                    return copy
                }
            ).map(\.id))
        changes += expenses.filter { edited.contains($0.id) }.map(HouseholdChange.saveExpense)
        changes += Self.saved(
            transfers,
            old.transfers.map {
                var copy = $0
                copy.fromAccountId = kept(copy.fromAccountId)
                copy.toAccountId = kept(copy.toAccountId)
                return copy
            }
        ).map(HouseholdChange.saveTransfer)
        changes += Self.saved(settlements, old.settlements).map(HouseholdChange.saveSettlement)

        let quantities = Dictionary(
            old.stock.map { ($0.id, $0.quantity) }, uniquingKeysWith: { first, _ in first })
        let stillListed = Set(shopping.map(\.id))
        let bought = Dictionary(
            grouping: old.shopping.filter { !stillListed.contains($0.id) }, by: \.stockItemId)
        for item in stock where item.quantity != quantities[item.id] ?? 0 {
            let delta = item.quantity - (quantities[item.id] ?? 0)
            // Two phones finishing the same cart fill the stock once, also when one of them
            // corrected the quantity meanwhile.
            let entries = delta > 0 ? bought[item.id] ?? [] : []
            let id =
                entries.isEmpty
                ? UUID()
                : UUID(sharedBy: "bought \(item.id)", of: entries.map(\.id))
            changes.append(.moveStock(id: id, item: item.id, delta: delta))
        }

        let listed = Dictionary(
            old.shopping.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for entry in shopping where listed[entry.id] == nil { changes.append(.addToList(entry)) }
        for entry in shopping {
            guard let old = listed[entry.id],
                (old.name, old.quantity, old.category)
                    != (entry.name, entry.quantity, entry.category)
            else { continue }
            changes.append(
                .editListItem(
                    entry.id, name: entry.name, quantity: entry.quantity, category: entry.category))
        }
        for entry in shopping where entry.inCartAt != listed[entry.id]?.inCartAt {
            changes.append(.setInCart(entry.id, at: entry.inCartAt))
        }

        // Categories and accounts last: records are moved out of them before they go.
        changes += Self.removed(.expenses, expenses, old.expenses)
        changes += Self.removed(.installments, installments, old.installments)
        changes += Self.removed(.shopping, shopping, old.shopping)
        changes += Self.removed(.stock, stock, old.stock)
        changes += Self.removed(.belongings, belongings, old.belongings)
        changes += Self.removed(.subscriptions, subscriptions, old.subscriptions)
        changes += Self.removed(.statements, statements, old.statements)
        changes += Self.removed(.goals, goals, old.goals)
        changes += Self.removed(.incomes, incomes, old.incomes)
        changes += Self.removed(.transfers, transfers, old.transfers)
        changes += Self.removed(.settlements, settlements, old.settlements)
        changes += Self.removed(.accounts, accounts, old.accounts)
        changes += Self.removed(.categories, categories, old.categories)
        return changes
    }

    private static func saved<Record: Identifiable & Equatable>(
        _ new: [Record], _ old: [Record]
    ) -> [Record] {
        let known = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return new.filter { known[$0.id] != $0 }
    }

    private static func removed<Record: Identifiable>(
        _ table: HouseholdChange.Table, _ new: [Record], _ old: [Record]
    ) -> [HouseholdChange] where Record.ID == UUID {
        let kept = Set(new.map(\.id))
        return old.filter { !kept.contains($0.id) }.map { .delete(table, $0.id) }
    }
}

extension StatementRecord {
    /// Without the payment, which is saved on its own.
    fileprivate var unpaid: StatementRecord {
        var copy = self
        copy.paidOn = nil
        copy.paidAccountId = nil
        return copy
    }
}

extension AccountRecord {
    /// Without the balance, which follows from the movements.
    fileprivate var uncounted: AccountRecord {
        var copy = self
        copy.balanceKurus = 0
        copy.countedDays = nil
        return copy
    }
}

extension ExpenseRecord {
    /// The mark follows from the account, so on its own it is no change worth sending.
    fileprivate var withoutMark: ExpenseRecord {
        var copy = self
        copy.fromSharedMoney = nil
        return copy
    }
}

extension StockRecord {
    /// Without the quantity, which is saved as movements.
    fileprivate var uncounted: StockRecord {
        var copy = self
        copy.quantity = 0
        return copy
    }
}
