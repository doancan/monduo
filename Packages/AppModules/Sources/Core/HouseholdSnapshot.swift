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

        public init(userId: UUID, role: HouseholdRole, displayName: String?) {
            self.userId = userId
            self.role = role
            self.displayName = displayName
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

    public init(
        me: UUID, household: Home, members: [Member], shopping: [ShoppingRecord] = [],
        stock: [StockRecord] = [], belongings: [BelongingRecord] = [],
        settings: BudgetSettings? = nil, categories: [CategoryRecord] = [],
        expenses: [ExpenseRecord] = [], installments: [InstallmentRecord] = [],
        subscriptions: [SubscriptionRecord] = [], statements: [StatementRecord] = [],
        goals: [GoalRecord] = [], incomes: [IncomeRecord] = []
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
    }
}
