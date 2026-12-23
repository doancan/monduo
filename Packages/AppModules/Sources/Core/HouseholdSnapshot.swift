import Foundation

public enum HouseholdRole: String, Codable, Sendable, CaseIterable {
    case owner, admin, member
}

/// Everything a household shares, as the signed-in member may see it. Money is whole kuruş.
public struct HouseholdSnapshot: Codable, Equatable, Sendable {
    public struct Home: Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String

        public init(id: UUID, name: String) {
            self.id = id
            self.name = name
        }
    }

    public struct Member: Codable, Equatable, Sendable {
        public var userId: UUID
        public var role: HouseholdRole
        public var displayName: String?
        /// Missing in caches and backups of earlier versions.
        public var joinedAt: Date?

        public init(
            userId: UUID, role: HouseholdRole, displayName: String?, joinedAt: Date? = nil
        ) {
            self.userId = userId
            self.role = role
            self.displayName = displayName
            self.joinedAt = joinedAt
        }
    }

    public var me: UUID
    public var household: Home
    /// In the order they joined.
    public var members: [Member]
    public var shopping: [ShoppingRecord]
    public var stock: [StockRecord]
    public var belongings: [BelongingRecord]
    public var settings: BudgetSettings?
    public var categories: [CategoryRecord]
    /// Newest first.
    public var expenses: [ExpenseRecord]
    public var installments: [InstallmentRecord]
    public var subscriptions: [SubscriptionRecord]
    public var statements: [StatementRecord]
    public var goals: [GoalRecord]
    public var incomes: [IncomeRecord]
    public var accounts: [AccountRecord]
    /// Newest first.
    public var transfers: [TransferRecord]
    /// Newest first.
    public var settlements: [SettlementRecord]

    public init(
        me: UUID, household: Home, members: [Member], shopping: [ShoppingRecord] = [],
        stock: [StockRecord] = [], belongings: [BelongingRecord] = [],
        settings: BudgetSettings? = nil, categories: [CategoryRecord] = [],
        expenses: [ExpenseRecord] = [], installments: [InstallmentRecord] = [],
        subscriptions: [SubscriptionRecord] = [], statements: [StatementRecord] = [],
        goals: [GoalRecord] = [], incomes: [IncomeRecord] = [], accounts: [AccountRecord] = [],
        transfers: [TransferRecord] = [], settlements: [SettlementRecord] = []
    ) {
        self.me = me
        self.household = household
        self.members = members
        self.shopping = shopping
        self.stock = stock
        self.belongings = belongings
        self.settings = settings
        self.categories = categories
        self.expenses = expenses
        self.installments = installments
        self.subscriptions = subscriptions
        self.statements = statements
        self.goals = goals
        self.incomes = incomes
        self.accounts = accounts
        self.transfers = transfers
        self.settlements = settlements
    }
}

extension HouseholdSnapshot {
    /// Written out for the keys that came after version 1.0: its caches and backups lack them, and a
    /// cache that cannot be read would take the unsent changes with it.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func list<Record: Decodable>(_ key: CodingKeys) throws -> [Record] {
            try values.decode([Record].self, forKey: key)
        }
        func newerList<Record: Decodable>(_ key: CodingKeys) throws -> [Record] {
            try values.decodeIfPresent([Record].self, forKey: key) ?? []
        }
        // The server lists paid statements apart, so that version 1.0 does not take them as waiting.
        let server = try decoder.container(keyedBy: ServerKeys.self)
        let paid = try server.decodeIfPresent([StatementRecord].self, forKey: .paidStatements) ?? []
        self.init(
            me: try values.decode(UUID.self, forKey: .me),
            household: try values.decode(Home.self, forKey: .household),
            members: try list(.members), shopping: try list(.shopping), stock: try list(.stock),
            belongings: try list(.belongings),
            settings: try values.decodeIfPresent(BudgetSettings.self, forKey: .settings),
            categories: try list(.categories), expenses: try list(.expenses),
            installments: try list(.installments), subscriptions: try list(.subscriptions),
            statements: try list(.statements) + paid, goals: try list(.goals),
            incomes: try list(.incomes), accounts: try newerList(.accounts),
            transfers: try newerList(.transfers), settlements: try newerList(.settlements))
    }

    private enum ServerKeys: String, CodingKey { case paidStatements }
}
