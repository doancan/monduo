import Core
import Foundation
import Supabase
import Testing

@testable import SupabaseBackend

@Suite("Household wire format")
struct HouseholdWireTests {
    let household = UUID()
    let user = UUID()

    /// Shaped like an answer of the live server.
    static let answer = """
        {"me":"1d8bb3ab-5ca2-4e6a-823b-6660dba26f3e",
         "household":{"id":"008d591d-32c1-41b3-84f6-77db0e378f5a","name":"Deneme","created_at":"2026-12-23T12:06:50.673897+00:00"},
         "members":[{"role":"owner","user_id":"1d8bb3ab-5ca2-4e6a-823b-6660dba26f3e","joined_at":"2026-12-23T12:06:50.673897+00:00","display_name":null,"household_id":"008d591d-32c1-41b3-84f6-77db0e378f5a"}],
         "shopping":[{"id":"68ac277b-52ac-4dfe-baea-b187d1c4043c","name":"Süt","note":null,"category":"dairy","quantity":null,"stock_item_id":null,"in_cart_at":"2026-12-23T12:06:55+00:00","in_cart_by":null,"created_by":null,"created_at":"2026-12-23T12:06:55.155493+00:00"}],
         "stock":[],"belongings":[],
         "settings":{"method":"payday","cash_kurus":100,"split_rule":"equal","buffer_kurus":100000,"household_id":"008d591d-32c1-41b3-84f6-77db0e378f5a","monthly_budget_kurus":2500000},
         "categories":[{"id":"39894de6-3de7-4a30-962a-02ab22dd44fc","name":"Market","color":"#298C6B","symbol":"cart","created_at":"2026-12-23T12:06:50.673897+00:00","limit_kurus":0}],
         "expenses":[{"id":"ab94da6d-5e34-439d-bb8b-bc5f0fb62aea","title":"Mikser","paid_by":null,"owner_id":"1d8bb3ab-5ca2-4e6a-823b-6660dba26f3e","spent_on":"2026-12-23","created_at":"2026-12-23T12:06:52.957533+00:00","visibility":"household","category_id":"39894de6-3de7-4a30-962a-02ab22dd44fc","amount_kurus":33334,"installment_plan_id":null}],
         "installments":[],"subscriptions":[],"statements":[],"goals":[],"incomes":[]}
        """

    @Test func theServersAnswerIsUnderstood() throws {
        let snapshot = try #require(
            try HouseholdWire.decoder.decode(HouseholdSnapshot?.self, from: Data(Self.answer.utf8)))
        #expect(snapshot.household.name == "Deneme")
        #expect(snapshot.settings?.monthlyBudgetKurus == 2_500_000)
        #expect(snapshot.expenses[0].spentOn.text == "2026-12-23")
        #expect(snapshot.expenses[0].categoryId == snapshot.categories[0].id)
        #expect(snapshot.shopping[0].inCartAt != nil)
        #expect(snapshot.shopping[0].createdAt != nil)
        #expect(snapshot.members[0].joinedAt != nil)
    }

    @Test func aUserWithoutAHouseholdGetsNone() throws {
        #expect(
            try HouseholdWire.decoder.decode(HouseholdSnapshot?.self, from: Data("null".utf8))
                == nil)
    }

    @Test func onlyWritableColumnsAreSentAndEmptyOnesAreCleared() throws {
        let expense = ExpenseRecord(
            id: UUID(), title: "Migros", amountKurus: 100, spentOn: CalendarDay(.now),
            visibility: .household, ownerId: user,
            createdAt: Date(timeIntervalSince1970: 1_798_070_400.25))
        let requests = try HouseholdWire.requests(
            for: [.saveExpense(expense)], household: household, user: user)
        guard case .upsert(let rows, _, _) = requests.first?.operation else {
            Issue.record("Expected an upsert")
            return
        }
        #expect(rows[0]["owner_id"] == nil)
        #expect(
            rows[0]["created_at"] == .string("2026-12-24T00:00:00.250Z"),
            "an undone deletion keeps when it was recorded")
        #expect(rows[0]["category_id"] == .null)
        #expect(rows[0]["household_id"] == .string(household.uuidString.lowercased()))
    }

    /// Without a mark, as earlier versions queued it, the server decides.
    @Test(arguments: [nil, false, true] as [Bool?])
    func whoseMoneyItWasIsSentAsKnown(_ mark: Bool?) throws {
        let expense = ExpenseRecord(
            id: UUID(), title: "Kira", amountKurus: 100, spentOn: CalendarDay(.now),
            visibility: .household, fromSharedMoney: mark)
        let requests = try HouseholdWire.requests(
            for: [.saveExpense(expense)], household: household, user: user)
        guard case .upsert(let rows, _, _) = requests.first?.operation else {
            Issue.record("Expected an upsert")
            return
        }
        #expect(rows[0]["from_shared_money"] == mark.map(AnyJSON.bool) ?? .null)
    }

    @Test func theQuantityOfStockIsNeverWritten() throws {
        let item = StockRecord(
            id: UUID(), name: "Süt", unit: "litre", minimum: 1, place: "", symbol: "drop",
            quantity: 5)
        let requests = try HouseholdWire.requests(
            for: [.saveStock(item)], household: household, user: user)
        guard case .upsert(let rows, _, _) = requests.first?.operation else {
            Issue.record("Expected an upsert")
            return
        }
        #expect(rows[0]["quantity"] == nil)
    }

    @Test func payingAStatementOnlyWritesThePayment() throws {
        let id = UUID()
        let day = try #require(CalendarDay(text: "2026-12-23"))
        let requests = try HouseholdWire.requests(
            for: [.payStatement(id, on: day)], household: household, user: user)
        #expect(requests.map(\.table) == ["card_statements"])
        #expect(
            requests.first?.operation
                == .update(["paid_on": .string("2026-12-23")], column: "id", ids: [id]))
    }

    @Test func takingAPaymentBackClearsBothColumns() throws {
        let id = UUID()
        let requests = try HouseholdWire.requests(
            for: [.reopenStatement(id)], household: household, user: user)
        #expect(
            requests.first?.operation
                == .update(["paid_on": .null, "paid_account_id": .null], column: "id", ids: [id]))
    }

    @Test func thePaidStatementsAndWhatWasCountedAreUnderstood() throws {
        let json = """
            {"me": "11111111-1111-4111-8111-111111111111",
             "household": {"id": "aaaaaaaa-0000-4000-8000-000000000001", "name": "Ev"},
             "members": [], "shopping": [], "stock": [], "belongings": [], "categories": [],
             "expenses": [], "installments": [], "subscriptions": [], "goals": [],
             "incomes": [], "statements": [],
             "accounts": [{"id": "bbbbbbbb-0000-4000-8000-000000000001", "name": "Banka",
                 "kind": "bank", "opening_kurus": 0, "opened_on": "2026-12-01",
                 "visibility": "household", "balance_kurus": -5,
                 "counted_days": [{"day": "2026-12-24", "kurus": -5}]}],
             "paid_statements": [{"id": "cccccccc-0000-4000-8000-000000000001", "bank": "Kart",
                 "amount_kurus": 5, "due_on": "2026-12-24", "paid_on": "2026-12-24"}],
             "settlements": [{"id": "dddddddd-0000-4000-8000-000000000001", "from_member": null,
                 "to_member": "11111111-1111-4111-8111-111111111111", "amount_kurus": 7,
                 "paid_on": "2026-12-24"}]}
            """
        let snapshot = try HouseholdWire.decoder.decode(
            HouseholdSnapshot.self, from: Data(json.utf8))
        #expect(snapshot.statements.map(\.paidOn) == [CalendarDay(text: "2026-12-24")])
        #expect(snapshot.accounts[0].countedDays?.map(\.kurus) == [-5])
        #expect(snapshot.settlements.map(\.amountKurus) == [7])
    }

    @Test func neighbouringChangesShareARequest() throws {
        let first = GoalRecord(
            id: UUID(), name: "Tatil", symbol: "star", savedKurus: 0, targetKurus: 1,
            deadline: CalendarDay(.now))
        var edited = first
        edited.savedKurus = 1
        let ids = [UUID(), UUID(), UUID()]
        let requests = try HouseholdWire.requests(
            for: [.saveGoal(first), .saveGoal(edited)] + ids.map { .delete(.shopping, $0) },
            household: household, user: user)
        #expect(requests.count == 2)
        guard case .upsert(let rows, _, _) = requests[0].operation else {
            Issue.record("Expected an upsert")
            return
        }
        // The same row twice in one statement would be refused.
        #expect(rows.count == 1)
        #expect(rows[0]["saved_kurus"] == .integer(1))
        #expect(requests[1].operation == .delete(ids))
    }
}
