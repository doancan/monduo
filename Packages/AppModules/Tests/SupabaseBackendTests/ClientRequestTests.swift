import Core
import Foundation
import Supabase
import Synchronization
import Testing

@testable import SupabaseBackend

/// What really goes over the wire, including the parts the SDK adds. The checked-in requests are
/// replayed against the real schema by `make verify-client-requests`.
///
/// After an intended change of the client, record them again:
/// `TEST_RUNNER_MONDUO_RECORD=1 make test-packages`
@Suite("Requests of the client", .serialized)
struct ClientRequestTests {
    /// Placeholders; the replay puts the ids of real users and of their household in their place.
    static let household = id(1)
    static let me = id(2)
    static let partner = id(3)

    static let recorded = URL(filePath: #filePath)
        .deletingLastPathComponent().appending(
            path: "../../../../supabase/tests/client/requests.json"
        )
        .standardizedFileURL

    @Test func theyMatchTheRecordedOnes() async throws {
        let repository = SupabaseHouseholdDataRepository(client: try await Self.signedInClient())
        var requests: [AnyJSON] = []

        func record(_ step: String, _ send: () async throws -> Void) async throws {
            StubbedServer.start { $0.path().hasSuffix("household_snapshot") ? "null" : "[]" }
            try await send()
            requests += StubbedServer.received.map {
                .object($0.merging(["step": .string(step)]) { _, step in step })
            }
        }
        try await record("snapshot") { _ = try await repository.snapshot() }
        try await record("allExpenses") { _ = try await repository.allExpenses() }
        for (detail, changes) in try Self.scenario() {
            let step = [Self.name(of: changes[0]), detail].filter { !$0.isEmpty }
            try await record(step.joined(separator: " ")) {
                try await repository.apply(changes, to: Self.household)
            }
        }

        let sent: [String: AnyJSON] = [
            "household": Self.text(Self.household), "me": Self.text(Self.me),
            "partner": Self.text(Self.partner), "requests": .array(requests),
        ]
        if ProcessInfo.processInfo.environment["MONDUO_RECORD"] != nil {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try (encoder.encode(sent) + Data("\n".utf8)).write(to: Self.recorded)
        }

        let expected = try JSONDecoder().decode(
            [String: AnyJSON].self, from: Data(contentsOf: Self.recorded))
        for (new, old) in zip(requests, expected["requests"]?.arrayValue ?? []) {
            #expect(new == old)
        }
        #expect(sent == expected, "The client changed: record the requests again and replay them")
    }

    /// The server may return fewer rows than asked for (`max_rows`), so a short page is not the
    /// last one.
    @Test func everyExpenseIsReadHoweverSmallThePagesAre() async throws {
        let repository = SupabaseHouseholdDataRepository(client: try await Self.signedInClient())
        StubbedServer.start { url in
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let offset = query.first { $0.name == "offset" }?.value.flatMap { Int($0) } ?? 0
            let rows = (offset..<max(offset, min(offset + 100, 250))).map {
                """
                {"id":"\(Self.id(UInt8($0)))","title":"Gider","amount_kurus":1,
                 "spent_on":"2026-12-20","visibility":"household"}
                """
            }
            return "[\(rows.joined(separator: ","))]"
        }

        let expenses = try await repository.allExpenses()

        #expect(expenses.map(\.id) == (0..<250).map { Self.id(UInt8($0)) })
    }

    // MARK: Scenario

    /// In an order the server accepts: a record exists before another one refers to it. Changes in
    /// one step travel in one request.
    private static func scenario() throws -> [(detail: String, changes: [HouseholdChange])] {
        let (category, goal, belonging, income) = (id(10), id(11), id(12), id(13))
        let (bank, savings, wallet) = (id(20), id(21), id(22))
        let (transfer, settlement, statement) = (id(23), id(24), id(25))
        let (stock, bill, plan) = (id(30), id(31), id(32))
        let (milk, bread) = (id(40), id(41))
        let (groceries, billPayment, share, gift) = (id(50), id(51), id(52), id(53))
        let day = try #require(CalendarDay(text: "2026-12-20"))
        let time = Date(timeIntervalSince1970: 1_797_760_800.25)

        let settings = BudgetSettings(
            monthlyBudgetKurus: 0, cashKurus: 0, bufferKurus: 100_000, method: "payday",
            splitRule: "equal")
        var newSettings = settings
        newSettings.monthlyBudgetKurus = 2_500_000
        newSettings.splitRule = "byIncome"

        return [
            ("", [.rename("Deniz")]),
            ("", [.saveSettings(BudgetSettingsChange(from: settings, to: newSettings))]),
            (
                "",
                [
                    .saveCategory(
                        CategoryRecord(
                            id: category, name: "Evcil hayvan", symbol: "pawprint",
                            color: "#298C6B", limitKurus: 50_000))
                ]
            ),
            (
                "shared",
                [
                    .saveAccount(
                        AccountRecord(
                            id: bank, name: "Banka", kind: .bank, openingKurus: 100_000,
                            openedOn: day, balanceKurus: 0)),
                    .saveAccount(
                        AccountRecord(
                            id: savings, name: "Birikim", kind: .savings, openingKurus: 0,
                            openedOn: day, balanceKurus: 0)),
                ]
            ),
            (
                "personal",
                [
                    .saveAccount(
                        AccountRecord(
                            id: wallet, name: "Cüzdan", kind: .cash, openingKurus: 5_000,
                            openedOn: day, visibility: .personal, ownerId: me, balanceKurus: 0))
                ]
            ),
            (
                "",
                [
                    .saveStock(
                        StockRecord(
                            id: stock, name: "Süt", unit: "litre", minimum: 1, place: "",
                            symbol: "drop", quantity: 0))
                ]
            ),
            (
                "",
                [
                    .saveBelonging(
                        BelongingRecord(
                            id: belonging, name: "Mikser", symbol: "fan", room: "Mutfak",
                            place: "Dolap", purchasedOn: day, priceKurus: 150_000, store: "Pazar",
                            warrantyEndsOn: nil, maintenance: ""))
                ]
            ),
            (
                "",
                [
                    .saveSubscription(
                        SubscriptionRecord(
                            id: bill, name: "Elektrik", amountKurus: 30_000, day: 20,
                            symbol: "bolt", startedOn: day, lastPaidOn: day, month: 12))
                ]
            ),
            (
                "",
                [
                    .saveStatement(
                        StatementRecord(
                            id: statement, bank: "Kart", amountKurus: 20_000, dueOn: day))
                ]
            ),
            ("withoutAccount", [.payStatement(statement, on: day)]),
            ("", [.reopenStatement(statement)]),
            ("fromAccount", [.payStatement(statement, on: day, from: bank)]),
            (
                "",
                [
                    .saveSettlement(
                        SettlementRecord(
                            id: settlement, fromMember: me, toMember: partner, amountKurus: 7_500,
                            paidOn: day))
                ]
            ),
            (
                "",
                [
                    .saveGoal(
                        GoalRecord(
                            id: goal, name: "Tatil", symbol: "star", savedKurus: 1_000,
                            targetKurus: 90_000, deadline: day))
                ]
            ),
            (
                "",
                [
                    .saveIncome(
                        IncomeRecord(
                            id: income, memberId: me, title: "Maaş", amountKurus: 3_000_000, day: 1)
                    )
                ]
            ),
            (
                "",
                [
                    .saveTransfer(
                        TransferRecord(
                            id: transfer, fromAccountId: bank, toAccountId: savings,
                            amountKurus: 10_000, movedOn: day))
                ]
            ),
            (
                "",
                [
                    .saveInstallment(
                        InstallmentRecord(
                            id: plan, title: "Koltuk", card: "Kart", categoryId: category,
                            monthlyKurus: 40_000, totalCount: 6, startedOn: day,
                            visibility: .household, paidBy: me, ownerId: me, createdAt: time))
                ]
            ),
            (
                "ofInstallment",
                [
                    .saveExpense(
                        ExpenseRecord(
                            id: share, title: "Koltuk 1/6", categoryId: category,
                            amountKurus: 40_000, spentOn: day, visibility: .household,
                            installmentPlanId: plan, paidBy: me, ownerId: me, createdAt: time,
                            fromSharedMoney: false))
                ]
            ),
            (
                "queuedByEarlierVersion",
                [
                    .saveExpense(
                        ExpenseRecord(
                            id: groceries, title: "Market", amountKurus: 12_500, spentOn: day,
                            visibility: .household, accountId: bank))
                ]
            ),
            (
                "ofBill",
                [
                    .saveExpense(
                        ExpenseRecord(
                            id: billPayment, title: "Elektrik", categoryId: category,
                            amountKurus: 30_000, spentOn: day, visibility: .household, paidBy: me,
                            ownerId: me, createdAt: time, accountId: bank, subscriptionId: bill,
                            fromSharedMoney: true))
                ]
            ),
            (
                "personal",
                [
                    .saveExpense(
                        ExpenseRecord(
                            id: gift, title: "Hediye", amountKurus: 2_000, spentOn: day,
                            visibility: .personal, paidBy: me, ownerId: me, createdAt: time,
                            accountId: wallet, fromSharedMoney: false))
                ]
            ),
            (
                "",
                [
                    .addToList(
                        ShoppingRecord(id: milk, name: "Süt", category: "dairy", stockItemId: stock)
                    ),
                    .addToList(
                        ShoppingRecord(id: bread, name: "Ekmek", quantity: "2", category: "bakery")),
                ]
            ),
            (
                "",
                [.editListItem(bread, name: "Tam buğday ekmek", quantity: nil, category: "pantry")]
            ),
            ("put", [.setInCart(milk, at: time), .setInCart(bread, at: time)]),
            ("takeOut", [.setInCart(bread, at: nil)]),
            ("bought", [.moveStock(id: id(60), item: stock, delta: 3)]),
            ("used", [.moveStock(id: id(61), item: stock, delta: -1)]),

            ("", [.delete(.expenses, share), .delete(.expenses, gift)]),
            ("", [.delete(.installments, plan)]),
            ("", [.delete(.shopping, milk), .delete(.shopping, bread)]),
            ("", [.delete(.stock, stock)]),
            ("", [.delete(.belongings, belonging)]),
            ("", [.delete(.subscriptions, bill)]),
            ("", [.delete(.statements, statement)]),
            ("", [.delete(.goals, goal)]),
            ("", [.delete(.incomes, income)]),
            ("", [.delete(.transfers, transfer)]),
            ("", [.delete(.settlements, settlement)]),
            ("", [.delete(.accounts, bank)]),
            ("", [.delete(.categories, category)]),
        ]
    }

    /// A new kind of change does not compile until it is named here; add it to the scenario too.
    private static func name(of change: HouseholdChange) -> String {
        switch change {
        case .rename: "rename"
        case .saveSettings: "saveSettings"
        case .saveCategory: "saveCategory"
        case .saveStock: "saveStock"
        case .saveBelonging: "saveBelonging"
        case .saveSubscription: "saveSubscription"
        case .saveStatement: "saveStatement"
        case .payStatement: "payStatement"
        case .reopenStatement: "reopenStatement"
        case .saveSettlement: "saveSettlement"
        case .saveGoal: "saveGoal"
        case .saveIncome: "saveIncome"
        case .saveAccount: "saveAccount"
        case .saveTransfer: "saveTransfer"
        case .saveInstallment: "saveInstallment"
        case .saveExpense: "saveExpense"
        case .addToList: "addToList"
        case .editListItem: "editListItem"
        case .setInCart: "setInCart"
        case .moveStock: "moveStock"
        case .delete(let table, _):
            switch table {
            case .shopping, .stock, .belongings, .categories, .expenses, .installments,
                .subscriptions, .statements, .goals, .incomes, .accounts, .transfers, .settlements:
                "delete \(table.rawValue)"
            }
        }
    }

    // MARK: Helpers

    private static func id(_ number: UInt8) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, number))
    }

    private static func text(_ id: UUID) -> AnyJSON { .string(id.uuidString.lowercased()) }

    private static func signedInClient() async throws -> SupabaseClient {
        let transport = URLSessionConfiguration.ephemeral
        transport.protocolClasses = [StubbedServer.self]
        let client = SupabaseClient(
            supabaseURL: try #require(URL(string: "http://127.0.0.1")), supabaseKey: "key",
            options: SupabaseClientOptions(
                auth: .init(
                    storage: InMemorySessionStorage(), autoRefreshToken: false,
                    emitLocalSessionAsInitialSession: true),
                global: .init(session: URLSession(configuration: transport))))
        StubbedServer.start { _ in
            """
            {"access_token":"token","token_type":"bearer","expires_in":3600,
             "expires_at":4102444800,"refresh_token":"refresh",
             "user":{"id":"\(me)","app_metadata":{},"user_metadata":{},"aud":"authenticated",
                     "created_at":"2026-12-20T10:00:00Z","updated_at":"2026-12-20T10:00:00Z"}}
            """
        }
        try await client.auth.signIn(email: "me@example.test", password: "password")
        return client
    }
}

/// Answers every request itself and keeps what was sent.
private final class StubbedServer: URLProtocol {
    typealias Answer = @Sendable (URL) -> String

    private static let state = Mutex<(answer: Answer, received: [[String: AnyJSON]])>(
        ({ _ in "" }, []))

    static var received: [[String: AnyJSON]] { state.withLock { $0.received } }

    /// Forgets what was sent before.
    static func start(_ answer: @escaping Answer) { state.withLock { $0 = (answer, []) } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url,
            let response = HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: nil,
                headerFields: ["Content-Type": "application/json"])
        else { return }
        let sent = Self.description(of: request, url: url)
        let answer = Self.state.withLock {
            $0.received.append(sent)
            return $0.answer(url)
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    /// The parts PostgREST acts on. Path and query stay encoded as they were sent.
    private static func description(of request: URLRequest, url: URL) -> [String: AnyJSON] {
        var headers: [String: AnyJSON] = [:]
        for name in ["Accept", "Content-Type", "Prefer"] {
            headers[name] = request.value(forHTTPHeaderField: name).map { .string($0) }
        }
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        return [
            "method": .string(request.httpMethod ?? ""),
            "path": .string(parts?.percentEncodedPath ?? ""),
            "query": .string(parts?.percentEncodedQuery ?? ""),
            "headers": .object(headers),
            "body": body(of: request).flatMap { try? JSONDecoder().decode(AnyJSON.self, from: $0) }
                ?? .null,
        ]
    }

    /// URLSession hands the body over as a stream.
    private static func body(of request: URLRequest) -> Data? {
        guard let stream = request.httpBodyStream else { return request.httpBody }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(contentsOf: buffer[..<count])
        }
        return data
    }
}
