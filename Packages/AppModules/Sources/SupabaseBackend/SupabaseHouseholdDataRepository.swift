import Core
import Foundation
import Supabase

struct SupabaseHouseholdDataRepository: HouseholdDataRepository {
    let client: SupabaseClient

    func snapshot() async throws(RepositoryError) -> HouseholdSnapshot? {
        try await authorizedRequest(client) {
            let data = try await client.rpc("household_snapshot").execute().data
            return try await HouseholdWire.decode(HouseholdSnapshot?.self, from: data)
        }
    }

    func allExpenses() async throws(RepositoryError) -> [ExpenseRecord] {
        try await authorizedRequest(client) {
            try await HouseholdWire.allRows { range in
                let data = try await client.from("expenses")
                    .select(
                        "id,title,category_id,amount_kurus,spent_on,visibility,installment_plan_id,paid_by,owner_id,created_at,account_id,subscription_id,from_shared_money"
                    )
                    .order("id")
                    .range(from: range.lowerBound, to: range.upperBound - 1)
                    .execute().data
                return try await HouseholdWire.decode([ExpenseRecord].self, from: data)
            }
        }
    }

    func apply(
        _ changes: [HouseholdChange], to household: UUID
    ) async throws(RepositoryError) {
        try await authorizedRequest(client) {
            let user = try await client.auth.session.user.id
            for request in try HouseholdWire.requests(
                for: changes, household: household, user: user)
            {
                try await send(request, household: household)
            }
        }
    }

    private func send(_ request: HouseholdWire.Request, household: UUID) async throws {
        let table = client.from(request.table)
        switch request.operation {
        case .upsert(let rows, let conflict, let keepsExisting):
            try await table.upsert(
                rows, onConflict: conflict, returning: .minimal, ignoreDuplicates: keepsExisting
            ).execute()
        case .update(let values, let column, let ids):
            try await table.update(values, returning: .minimal)
                .eq("household_id", value: household).in(column, values: ids).execute()
        case .delete(let ids):
            try await table.delete(returning: .minimal)
                .eq("household_id", value: household).in("id", values: ids).execute()
        }
    }
}

/// Table and column names of the household's data, and how changes become requests.
enum HouseholdWire {
    struct Request: Equatable {
        enum Operation: Equatable {
            case upsert([[String: AnyJSON]], conflict: String, keepsExisting: Bool)
            case update([String: AnyJSON], column: String, ids: [UUID])
            case delete([UUID])
        }

        var table: String
        var operation: Operation
    }

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            guard let date = timestamp(from: text) else {
                throw DecodingError.dataCorrupted(
                    .init(codingPath: decoder.codingPath, debugDescription: "Not a timestamp"))
            }
            return date
        }
        return decoder
    }()

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(
                date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        return encoder
    }()

    /// Every row of a table, read in pages. The server answers with at most its own `max_rows`,
    /// whatever was asked for, so only an empty page says that nothing is left.
    static func allRows<Row>(
        _ page: (Range<Int>) async throws -> [Row]
    ) async throws -> [Row] {
        let size = 1000
        var all: [Row] = []
        while true {
            let rows = try await page(all.count..<all.count + size)
            if rows.isEmpty { return all }
            all += rows
        }
    }

    /// Reads an answer off the caller's actor: years of records take too long for the main thread.
    @concurrent
    static func decode<Value: Decodable & Sendable>(
        _ type: Value.Type, from data: Data
    ) async throws -> Value {
        try decoder.decode(type, from: data)
    }

    static func timestamp(from text: String) -> Date? {
        let precise = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return (try? precise.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
    }

    /// The columns the app may write. The server assigns the others and refuses them.
    private static let columns: [String: [String]] = [
        "shopping_items": ["id", "name", "category", "quantity", "stock_item_id"],
        "stock_items": ["id", "name", "unit", "minimum", "place", "symbol"],
        "belongings": [
            "id", "name", "symbol", "room", "place", "purchased_on", "price_kurus", "store",
            "warranty_ends_on", "maintenance",
        ],
        "budget_settings": [
            "monthly_budget_kurus", "cash_kurus", "buffer_kurus", "method", "split_rule",
        ],
        "budget_categories": ["id", "name", "symbol", "color", "limit_kurus"],
        "installment_plans": [
            "id", "title", "card", "category_id", "monthly_kurus", "total_count", "started_on",
            "visibility", "paid_by", "created_at",
        ],
        "expenses": [
            "id", "title", "category_id", "amount_kurus", "spent_on", "visibility",
            "installment_plan_id", "paid_by", "account_id", "subscription_id", "from_shared_money",
            "created_at",
        ],
        "subscriptions": [
            "id", "name", "amount_kurus", "day", "symbol", "started_on", "last_paid_on", "month",
        ],
        "card_statements": ["id", "bank", "amount_kurus", "due_on"],
        "savings_goals": ["id", "name", "symbol", "saved_kurus", "target_kurus", "deadline"],
        "incomes": ["id", "member_id", "title", "amount_kurus", "day"],
        "accounts": ["id", "name", "kind", "opening_kurus", "opened_on", "visibility"],
        "settlement_payments": ["id", "from_member", "to_member", "amount_kurus", "paid_on"],
        "account_transfers": [
            "id", "from_account_id", "to_account_id", "amount_kurus", "moved_on",
        ],
    ]

    private static func table(_ table: HouseholdChange.Table) -> String {
        switch table {
        case .shopping: "shopping_items"
        case .stock: "stock_items"
        case .belongings: "belongings"
        case .categories: "budget_categories"
        case .expenses: "expenses"
        case .installments: "installment_plans"
        case .subscriptions: "subscriptions"
        case .statements: "card_statements"
        case .goals: "savings_goals"
        case .incomes: "incomes"
        case .accounts: "accounts"
        case .transfers: "account_transfers"
        case .settlements: "settlement_payments"
        }
    }

    /// Only the writable columns, with an explicit null for a missing value so that clearing a
    /// field reaches the server.
    private static func row(
        _ record: some Encodable, table: String, household: UUID
    ) throws -> [String: AnyJSON] {
        let encoded = try JSONDecoder().decode(
            [String: AnyJSON].self, from: encoder.encode(record))
        var row: [String: AnyJSON] = ["household_id": .string(household.uuidString.lowercased())]
        for column in columns[table] ?? [] { row[column] = encoded[column] ?? .null }
        return row
    }

    /// Neighbouring changes of the same kind travel in one request.
    static func requests(
        for changes: [HouseholdChange], household: UUID, user: UUID
    ) throws -> [Request] {
        var requests: [Request] = []
        var rows: Rows?
        func flush() {
            if let rows { requests.append(rows.request) }
            rows = nil
        }
        for change in changes {
            let next = try request(for: change, household: household, user: user)
            // Settings rows hold different columns, so they stay apart.
            if case .upsert(let new, let conflict, let keeps) = next.operation,
                next.table != "budget_settings"
            {
                if rows?.accepts(next.table, conflict: conflict, keepsExisting: keeps) != true {
                    flush()
                    rows = Rows(table: next.table, conflict: conflict, keepsExisting: keeps)
                }
                for row in new { rows?.add(row) }
                continue
            }
            flush()
            if let last = requests.last, let merged = merge(last, next) {
                requests[requests.count - 1] = merged
            } else {
                requests.append(next)
            }
        }
        flush()
        return requests
    }

    /// Rows of one request, collected in linear time: restoring a backup sends thousands.
    private struct Rows {
        let table: String
        let conflict: String
        let keepsExisting: Bool
        private var rows: [[String: AnyJSON]] = []
        private var positions: [AnyJSON: Int] = [:]

        init(table: String, conflict: String, keepsExisting: Bool) {
            self.table = table
            self.conflict = conflict
            self.keepsExisting = keepsExisting
        }

        var request: Request {
            Request(
                table: table,
                operation: .upsert(rows, conflict: conflict, keepsExisting: keepsExisting))
        }

        func accepts(_ table: String, conflict: String, keepsExisting: Bool) -> Bool {
            self.table == table && self.conflict == conflict
                && self.keepsExisting == keepsExisting
        }

        /// One statement may not touch a row twice: the newer version replaces the older.
        mutating func add(_ row: [String: AnyJSON]) {
            guard let key = row[conflict] else { return rows.append(row) }
            if let position = positions[key] {
                rows[position] = row
            } else {
                positions[key] = rows.count
                rows.append(row)
            }
        }
    }

    private static func request(
        for change: HouseholdChange, household: UUID, user: UUID
    ) throws -> Request {
        func save(_ record: some Encodable, in table: String, conflict: String = "id") throws
            -> Request
        {
            Request(
                table: table,
                operation: .upsert(
                    [try row(record, table: table, household: household)], conflict: conflict,
                    keepsExisting: false))
        }
        switch change {
        case .rename(let name):
            return Request(
                table: "household_members",
                operation: .update(["display_name": .string(name)], column: "user_id", ids: [user]))
        case .saveSettings(let change):
            var request = try save(change, in: "budget_settings", conflict: "household_id")
            if case .upsert(let rows, let conflict, let keeps) = request.operation {
                // Only what changed; a missing column keeps its value.
                request.operation = .upsert(
                    rows.map { $0.filter { $0.value != .null } }, conflict: conflict,
                    keepsExisting: keeps)
            }
            return request
        case .saveCategory(let record): return try save(record, in: "budget_categories")
        case .saveStock(let record): return try save(record, in: "stock_items")
        case .saveBelonging(let record): return try save(record, in: "belongings")
        case .saveSubscription(let record): return try save(record, in: "subscriptions")
        case .saveStatement(let record): return try save(record, in: "card_statements")
        case .payStatement(let id, let day, let account):
            var values: [String: AnyJSON] = ["paid_on": .string(day.text)]
            values["paid_account_id"] = account.map { .string($0.uuidString.lowercased()) }
            return Request(
                table: "card_statements", operation: .update(values, column: "id", ids: [id]))
        case .reopenStatement(let id):
            return Request(
                table: "card_statements",
                operation: .update(
                    ["paid_on": .null, "paid_account_id": .null], column: "id", ids: [id]))
        case .saveSettlement(let record): return try save(record, in: "settlement_payments")
        case .saveGoal(let record): return try save(record, in: "savings_goals")
        case .saveIncome(let record): return try save(record, in: "incomes")
        case .saveAccount(let record): return try save(record, in: "accounts")
        case .saveTransfer(let record): return try save(record, in: "account_transfers")
        case .saveInstallment(let record): return try save(record, in: "installment_plans")
        case .saveExpense(let record): return try save(record, in: "expenses")
        case .addToList(let record):
            return Request(
                table: "shopping_items",
                operation: .upsert(
                    [try row(record, table: "shopping_items", household: household)],
                    conflict: "id", keepsExisting: true))
        case .editListItem(let id, let name, let quantity, let category):
            return Request(
                table: "shopping_items",
                operation: .update(
                    [
                        "name": .string(name), "quantity": quantity.map { .string($0) } ?? .null,
                        "category": .string(category),
                    ], column: "id", ids: [id]))
        case .setInCart(let id, let date):
            let value: AnyJSON =
                date.map { .string($0.formatted(.iso8601)) } ?? .null
            return Request(
                table: "shopping_items",
                operation: .update(["in_cart_at": value], column: "id", ids: [id]))
        case .moveStock(let id, let item, let delta):
            return Request(
                table: "stock_movements",
                operation: .upsert(
                    [
                        [
                            "id": .string(id.uuidString.lowercased()),
                            "household_id": .string(household.uuidString.lowercased()),
                            "stock_item_id": .string(item.uuidString.lowercased()),
                            "delta": .integer(delta),
                        ]
                    ], conflict: "id", keepsExisting: true))
        case .delete(let table, let id):
            return Request(table: Self.table(table), operation: .delete([id]))
        }
    }

    private static func merge(_ first: Request, _ second: Request) -> Request? {
        guard first.table == second.table else { return nil }
        switch (first.operation, second.operation) {
        case (
            .update(let values, let column, let ids), .update(let others, let otherColumn, let more)
        )
        where values == others && column == otherColumn:
            return Request(
                table: first.table, operation: .update(values, column: column, ids: ids + more))
        case (.delete(let ids), .delete(let more)):
            return Request(table: first.table, operation: .delete(ids + more))
        default:
            return nil
        }
    }
}
