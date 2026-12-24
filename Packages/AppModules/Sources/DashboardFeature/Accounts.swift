import Core
import Foundation

/// Where the household keeps money (ADR-0013).
struct Account: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var kind = AccountKind.bank
    /// The balance before the movements of `openedOn`.
    var opening: Decimal
    var openedOn: Date
    var isPersonal = false
    var ownerID: Member.ID?
    /// Movements the server counted and this phone cannot see: old spending, others' personal ones.
    var unseen: Decimal = 0
    /// The part of `unseen` with a known, recent day, as far as the server told.
    var unseenDays: [Date: Decimal] = [:]
    /// Follows from the above and the movements; see `recalculateBalances`.
    var balance: Decimal

    /// Counts towards "safe to spend": shared, and not put aside.
    var isSpendable: Bool { !isPersonal && kind != .savings }
}

/// Money moved between two accounts. A side is nil when that account was deleted or is somebody
/// else's personal one.
struct AccountTransfer: Identifiable, Hashable {
    var id = UUID()
    var from: Account.ID?
    var to: Account.ID?
    var amount: Decimal
    var date: Date
}

/// One line of an account's history; negative when money left it.
struct AccountMovement: Identifiable, Hashable {
    enum Source: Hashable {
        case expense(Expense)
        case statement(bank: String)
        case transfer(AccountTransfer)
    }

    let id: UUID
    let date: Date
    let amount: Decimal
    let source: Source
}

extension HouseholdStore {
    var spendableAccounts: [Account] { accounts.filter(\.isSpendable) }

    /// Money the household can spend today.
    var cashOnHand: Decimal {
        usesFirstVersionCash
            ? cashFromFirstVersion : spendableAccounts.reduce(0) { $0 + $1.balance }
    }

    /// Whether the household keeps the money in its accounts up to date here.
    var tracksCash: Bool {
        !spendableAccounts.isEmpty || (usesFirstVersionCash && cashFromFirstVersion != 0)
    }

    /// The old total counts only until there is a shared account, also one that was put aside.
    private var usesFirstVersionCash: Bool { !accounts.contains { !$0.isPersonal } }

    func account(_ id: Account.ID?) -> Account? { accounts.first { $0.id == id } }

    /// Accounts `member` can pay from: a personal account is only its owner's.
    func accounts(payableBy member: Member?) -> [Account] {
        accounts.filter { $0.kind != .savings && (!$0.isPersonal || member == nil || member == me) }
    }

    /// Everything that changed the balance since it was entered, newest first.
    func movements(of account: Account) -> [AccountMovement] {
        movements(of: account.id, since: account.openedOn).sorted { $0.date > $1.date }
    }

    private func movements(of id: Account.ID, since start: Date) -> [AccountMovement] {
        let spent = expenses.lazy.filter { $0.accountID == id && $0.date >= start }.map {
            AccountMovement(id: $0.id, date: $0.date, amount: -$0.amount, source: .expense($0))
        }
        let statements = paidStatements.compactMap { statement -> AccountMovement? in
            guard statement.paidAccountId == id,
                let date = statement.paidOn?.date(calendar: dayCalendar), date >= start
            else { return nil }
            return AccountMovement(
                id: statement.id, date: date, amount: -Decimal(kurus: statement.amountKurus),
                source: .statement(bank: statement.bank))
        }
        let moved = transfers.filter { ($0.from == id || $0.to == id) && $0.date >= start }.map {
            AccountMovement(
                id: $0.id, date: $0.date, amount: $0.from == id ? -$0.amount : $0.amount,
                source: .transfer($0))
        }
        return Array(spent) + statements + moved
    }

    /// The net movement of each of `days`. The records are gone through once for all of them:
    /// there are thousands, and this runs whenever the household is read or written.
    private func totals(of id: Account.ID, on days: [Date]) -> [Decimal] {
        guard let first = days.min() else { return [] }
        let recent = movements(of: id, since: first)
        return days.map { day in
            recent.reduce(0) {
                dayCalendar.isDate($1.date, inSameDayAs: day) ? $0 + $1.amount : $0
            }
        }
    }

    /// What the server counted per day, as far as it is known here.
    func countedDays(of account: Account) -> [DayTotal]? {
        guard !account.unseenDays.isEmpty else { return nil }
        let days = account.unseenDays.sorted { $0.key < $1.key }
        return zip(days, totals(of: account.id, on: days.map(\.key))).map { entry, known in
            DayTotal(
                day: CalendarDay(entry.key, calendar: dayCalendar),
                kurus: (entry.value + known).kurus)
        }
    }

    /// Takes over the server's daily totals: what the records here do not explain is unseen.
    func adoptCountedDays(_ counted: [DayTotal], of id: Account.ID) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        let dates = counted.map { $0.day.date(calendar: dayCalendar) }
        let days = zip(zip(dates, counted), totals(of: id, on: dates)).map { entry, known in
            (entry.0, Decimal(kurus: entry.1.kurus) - known)
        }
        let unseen = Dictionary(days, uniquingKeysWith: { first, _ in first })
        if accounts[index].unseenDays != unseen { accounts[index].unseenDays = unseen }
    }

    private func total(of id: Account.ID, since start: Date) -> Decimal {
        movements(of: id, since: start).reduce(0) { $0 + $1.amount }
    }

    func recalculateBalances() {
        for index in accounts.indices {
            let account = accounts[index]
            let balance =
                account.opening + account.unseen + total(of: account.id, since: account.openedOn)
            if account.balance != balance { accounts[index].balance = balance }
        }
    }

    /// Takes the server's balances: what the movements here do not explain, this phone cannot see.
    func adoptBalances() {
        for index in accounts.indices {
            let account = accounts[index]
            let unseen =
                account.balance - account.opening
                - total(of: account.id, since: account.openedOn)
            if account.unseen != unseen { accounts[index].unseen = unseen }
        }
    }

    // MARK: Actions

    func addAccount(
        name: String, kind: AccountKind, balance: Decimal, isPersonal: Bool, now: Date = .now
    ) {
        let name = name.fitted(40)
        guard !name.isEmpty else { return }
        accounts.append(
            Account(
                name: name, kind: kind, opening: balance,
                openedOn: dayCalendar.startOfDay(for: now),
                isPersonal: isPersonal, ownerID: me.id, balance: balance))
    }

    func update(_ account: Account, name: String, kind: AccountKind, isPersonal: Bool) {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        let name = name.fitted(40)
        if !name.isEmpty { accounts[index].name = name }
        accounts[index].kind = kind
        // Only whoever added an account can keep it to themselves.
        if canMakePersonal(account) { accounts[index].isPersonal = isPersonal }
    }

    func canMakePersonal(_ account: Account) -> Bool { account.ownerID == me.id }

    /// The balance the member reads in the bank app. It already contains everything up to now, so
    /// counting starts again today.
    func setBalance(of account: Account, to balance: Decimal, now: Date = .now) {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        let today = dayCalendar.startOfDay(for: now)
        let account = accounts[index]
        // Of what cannot be seen, only today's part still needs counting.
        let recent = account.unseenDays.filter { $0.key >= today }
        let unseen = account.openedOn == today ? account.unseen : recent.values.reduce(0, +)
        accounts[index].unseen = unseen
        accounts[index].unseenDays = recent
        accounts[index].openedOn = today
        accounts[index].opening = balance - unseen - total(of: account.id, since: today)
        recalculateBalances()
    }

    /// The records stay; they only lose the account.
    func delete(_ account: Account) {
        accounts.removeAll { $0.id == account.id }
        isLoading = true
        for index in expenses.indices where expenses[index].accountID == account.id {
            expenses[index].accountID = nil
        }
        for index in transfers.indices {
            if transfers[index].from == account.id { transfers[index].from = nil }
            if transfers[index].to == account.id { transfers[index].to = nil }
        }
        transfers.removeAll { $0.from == nil && $0.to == nil }
        for index in paidStatements.indices where paidStatements[index].paidAccountId == account.id
        {
            paidStatements[index].paidAccountId = nil
        }
        isLoading = false
        if spendableAccounts.isEmpty { cashFromFirstVersion = 0 }
        recalculate()
    }

    func transfer(_ amount: Decimal, from: Account, to: Account, on date: Date = .now) {
        guard amount > 0, from.id != to.id else { return }
        let transfer = AccountTransfer(from: from.id, to: to.id, amount: amount, date: date)
        transfers.insert(transfer, at: 0)
        offerUndo(String(localized: "\(to.name) hesabına aktarıldı")) { store in
            store.transfers.removeAll { $0.id == transfer.id }
        }
    }

    /// Most transfers put money aside, so savings receive it unless something else is chosen.
    func usualTransfer(with account: Account?) -> (from: Account.ID?, to: Account.ID?) {
        let savings = accounts.first { $0.kind == .savings }
        if let account, account.kind == .savings {
            return (accounts.first { $0.kind != .savings }?.id, account.id)
        }
        let source = account ?? accounts.first { $0.kind != .savings } ?? accounts.first
        let other = accounts.first { $0.id != source?.id }
        return (source?.id, savings?.id == source?.id ? other?.id : savings?.id ?? other?.id)
    }
}
