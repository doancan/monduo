import DesignSystem
import SwiftUI

struct Member: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var role: String
    let color: Color
    var isAdult = true
    /// Position in the order of joining.
    var order = 0
    /// Nil when unknown, which counts as always.
    var joinedAt: Date?
    var initial: String { String(name.prefix(1)) }

    /// Stands in for somebody who has left; the shared records stay.
    static let former = Member(
        name: String(localized: "Eski üye"), role: "", color: .gray, isAdult: false)
}

struct ShoppingEntry: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var quantity: String
    var category: String
    var addedBy: Member
    var isInCart = false
    var linkedStockID: StockItem.ID?
    var inCartAt: Date?
    var createdAt: Date = .now
}

struct StockItem: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var quantity: Int
    var unit: String
    var minimum: Int
    var place: String
    var symbol: String
    var isLow: Bool { quantity <= minimum }
}

struct Belonging: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var symbol: String
    var room: String
    var path: [String]
    var purchased: Date?
    var price: Decimal
    var store: String
    var warrantyEnds: Date?
    var documents: [String]
    var maintenance: String?
}

/// Who can see a record (ADR-0009): the whole household, only the adults, or only its owner.
enum Visibility: String, CaseIterable, Hashable {
    case household = "Ortak"
    case partners = "Eşimle"
    case personal = "Kişisel"

    var symbol: String {
        switch self {
        case .household: "house"
        case .partners: "person.2"
        case .personal: "lock"
        }
    }

    var explanation: String {
        switch self {
        case .household: String(localized: "Evdeki herkes görür, ortak bütçeye yazılır.")
        case .partners:
            String(
                localized:
                    "Yalnızca yetişkinler görür (ör. çocuklara sürpriz). Ortak bütçeye yazılır.")
        case .personal: String(localized: "Yalnızca siz görürsünüz; ortak toplamlara hiç girmez.")
        }
    }
}

struct Expense: Identifiable, Hashable {
    var id = UUID()
    var title: String
    var category: String
    var amount: Decimal
    var date: Date
    var paidBy: Member
    var visibility: Visibility = .household
    /// The instalment plan this first share belongs to.
    var planID: Installment.ID?
    /// Who recorded it, when known. Only they can make it personal.
    var ownerID: Member.ID?
    var createdAt: Date = .now
    /// The account it was paid from; nil by credit card, which is paid with the statement.
    var accountID: Account.ID?
    /// The bill it paid.
    var subscriptionID: Subscription.ID?
    /// It was paid from an account that was shared at the time. Kept when the account changes hands
    /// or goes, so that no old debt appears or disappears.
    var isSharedMoney = false
    var isPersonal: Bool { visibility == .personal }
}

/// A member's salary or other regular income and the day it arrives.
struct IncomeSource: Identifiable, Hashable {
    var id = UUID()
    var member: Member
    var title: String
    var amount: Decimal
    var day: Int
}

/// "How much can we spend per day until the next income?", with every deduction visible.
struct SafeToSpend {
    struct Line: Identifiable {
        var id = UUID()
        let title: String
        let amount: Decimal
    }

    let cash: Decimal
    let deductions: [Line]
    let buffer: Decimal
    let nextIncome: IncomeSource?
    let nextIncomeDate: Date
    let days: Int

    var available: Decimal { max(0, cash - deductions.reduce(0) { $0 + $1.amount } - buffer) }
    var perDay: Decimal { available / Decimal(max(1, days)) }
}

enum SplitRule: String, CaseIterable, Hashable {
    case equal = "Eşit"
    case byIncome = "Gelire orantılı"
}

enum BudgetMethod: String, CaseIterable, Hashable {
    case payday = "Maaş döngüsü"
    case monthly = "Takvim ayı"
    case envelope = "Zarf"
    case zeroBased = "Sıfır tabanlı"

    var explanation: String {
        switch self {
        case .payday:
            String(localized: "Dönem maaş gününden maaş gününe sürer. Çoğu aile için önerilir.")
        case .monthly: String(localized: "Dönem ayın 1'inden sonuna sürer.")
        case .envelope:
            String(localized: "Her kategoriye baştan para ayrılır; zarf bitince o kategori durur.")
        case .zeroBased: String(localized: "Gelirin her lirası bir kategoriye ya da hedefe atanır.")
        }
    }
}

struct BudgetCategory: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var symbol: String
    var color: Color = .monduoAccentText
    var spent: Decimal
    var limit: Decimal
    var ratio: Double { limit > 0 ? NSDecimalNumber(decimal: spent / limit).doubleValue : 0 }
    /// One threshold everywhere: copy, colour and alerts all use 80% (FR-012).
    var isNearLimit: Bool { ratio >= HouseholdStore.limitWarningRatio }
}

/// A card purchase split into monthly instalments; only this month's share counts in the budget.
struct Installment: Identifiable, Hashable {
    var id = UUID()
    var title: String
    var card: String
    var category: String
    var monthly: Decimal
    var totalCount: Int
    var startedOn: Date = .now
    var visibility: Visibility = .household
    var paidBy: Member?
    var ownerID: Member.ID?
    /// When it was recorded, if known.
    var createdAt: Date?

    /// Calendar months since the purchase; 0 in the month of the first share.
    func monthsSinceStart(asOf date: Date = .now) -> Int {
        Self.monthIndex(date) - Self.monthIndex(startedOn)
    }
    /// Shares due up to and including this month.
    var paidCount: Int { min(totalCount, max(0, monthsSinceStart()) + 1) }
    var isActive: Bool { monthsSinceStart() < totalCount }
    var remaining: Decimal { monthly * Decimal(totalCount - paidCount) }

    /// Months on one running count, so that they can be subtracted.
    static func monthIndex(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.year, .month], from: date)
        return (parts.year ?? 0) * 12 + (parts.month ?? 1) - 1
    }

    /// Equal shares in whole kuruş; the first one carries the remainder (AC-4).
    static func shares(of total: Decimal, count: Int) -> [Decimal] {
        guard count > 1 else { return [total] }
        var exact = total / Decimal(count)
        var share = Decimal()
        NSDecimalRound(&share, &exact, 2, total < 0 ? .up : .down)
        return [total - share * Decimal(count - 1)] + Array(repeating: share, count: count - 1)
    }
}

/// What Quick add opens with.
public enum QuickAddKind: String, CaseIterable, Sendable {
    case expense = "Harcama"
    case shopping = "Alışveriş"
    case stock = "Stok"
}

struct Subscription: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var amount: Decimal
    var day: Int
    var symbol: String
    var since: Date = Calendar.current.date(byAdding: .month, value: -14, to: .now) ?? .now
    var lastPaid: Date?
    /// 1…12 for a bill that comes once a year; every month otherwise.
    var month: Int?

    /// The next payment day, today included; the one after it when this one has already been paid.
    func nextRenewal(on today: Date) -> Date {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today) ?? today
        var next = nextDay(after: yesterday)
        while isPaid(next) { next = nextDay(after: next) }
        return next
    }

    /// The last payment if it is still open and closer than the next one, because bills are often
    /// paid a few days late.
    private func openRenewal(on today: Date) -> Date {
        let calendar = Calendar.current
        let next = nextRenewal(on: today)
        let before =
            calendar.date(byAdding: month == nil ? .month : .year, value: -1, to: today) ?? today
        let last = nextDay(after: before)
        let start = calendar.startOfDay(for: today)
        guard last < start, !isPaid(last),
            start.timeIntervalSince(last) <= next.timeIntervalSince(start)
        else { return next }
        return last
    }

    /// The payment to show, and the one that "paid" refers to: an unpaid one stays until the next one is closer. What came before the
    /// bill was added was never missed.
    func due(on today: Date) -> Date {
        let calendar = Calendar.current
        let open = openRenewal(on: today)
        let isMissed = open < calendar.startOfDay(for: today)
        return isMissed && open < calendar.startOfDay(for: since) ? nextRenewal(on: today) : open
    }

    func isOverdue(on today: Date) -> Bool {
        due(on: today) < Calendar.current.startOfDay(for: today)
    }

    /// Whether there is a payment to mark. Bills can be paid up to two weeks early; a late payment
    /// is at most half a month late, so a second tap never pays the next one. The first payment of
    /// a monthly bill can be marked at any time; for a yearly one that would skip a whole year.
    func canBePaid(on today: Date) -> Bool {
        (lastPaid == nil && month == nil)
            || due(on: today).timeIntervalSince(today) < 60 * 60 * 24 * 14
    }

    /// The day of a bill can change by a few days, so "paid" covers what is due shortly after it.
    private func isPaid(_ date: Date) -> Bool {
        guard let lastPaid else { return false }
        return date.timeIntervalSince(lastPaid)
            < (month == nil ? Self.nearlyAMonth : Self.nearlyAYear)
    }

    /// With the last payment moved to the new schedule, so that the next one is not taken as paid.
    func rescheduled(day: Int, month: Int?, on today: Date) -> Subscription {
        var copy = self
        (copy.day, copy.month) = (day, month)
        guard let lastPaid, let month, month != self.month else { return copy }
        let calendar = Calendar.current
        let candidates = [-1, 0, 1].compactMap { offset -> Date? in
            calendar.date(byAdding: .year, value: offset, to: lastPaid)
                .flatMap { calendar.dateInterval(of: .year, for: $0)?.start }
                .flatMap { calendar.date(byAdding: .second, value: -1, to: $0) }
                .map(copy.nextDay)
        }
        // A monthly payment covers the yearly one only when both fall in the same month. A yearly
        // one can move by a few months; further ahead it is the next payment.
        let end =
            self.month == nil
            ? calendar.dateInterval(of: .month, for: lastPaid)?.end
            : calendar.date(byAdding: .month, value: 4, to: lastPaid)
        // A new day that has already passed belongs to the payment made this year: it is not missed.
        let nextYear = calendar.date(byAdding: .month, value: 11, to: lastPaid) ?? lastPaid
        let limit = max(end ?? lastPaid, min(calendar.startOfDay(for: today), nextYear))
        copy.lastPaid = candidates.last { $0 < limit } ?? lastPaid
        return copy
    }

    private func nextDay(after date: Date) -> Date {
        guard let month else {
            return HouseholdStore.nextOccurrence(of: day, after: date, isPayday: false)
        }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let year = calendar.component(.year, from: start)
        return (year...year + 1)
            .compactMap { year -> Date? in
                guard
                    let first = calendar.date(from: DateComponents(year: year, month: month)),
                    let days = calendar.range(of: .day, in: .month, for: first)
                else { return nil }
                return calendar.date(byAdding: .day, value: min(day, days.count) - 1, to: first)
            }
            .first { $0 > start } ?? start
    }

    private static let nearlyAMonth: TimeInterval = 60 * 60 * 24 * 20
    private static let nearlyAYear: TimeInterval = 60 * 60 * 24 * 240

    /// Its part of a month, to compare and add up with the others.
    var monthlyAmount: Decimal { month == nil ? amount : amount / 12 }

    var monthsActive: Int {
        max(1, Calendar.current.dateComponents([.month], from: since, to: .now).month ?? 1)
    }
}

/// A well-known service offered when adding a subscription (no brand logos: SF Symbols only).
struct ServiceTemplate: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let group: String
    let symbol: String
    let typicalAmount: Decimal

    static let catalog: [ServiceTemplate] = [
        .init(
            name: "Netflix", group: String(localized: "Dizi ve film"), symbol: "play.tv",
            typicalAmount: 229.99),
        .init(
            name: "Disney+", group: String(localized: "Dizi ve film"), symbol: "sparkles.tv",
            typicalAmount: 134.99),
        .init(
            name: "Amazon Prime", group: String(localized: "Dizi ve film"), symbol: "shippingbox",
            typicalAmount: 69.90
        ),
        .init(
            name: "Exxen", group: String(localized: "Dizi ve film"), symbol: "sportscourt",
            typicalAmount: 199.90),
        .init(
            name: "BluTV", group: String(localized: "Dizi ve film"), symbol: "film",
            typicalAmount: 149.90),
        .init(
            name: "YouTube Premium", group: String(localized: "Müzik"), symbol: "play.rectangle",
            typicalAmount: 79.99),
        .init(
            name: "Spotify Aile", group: String(localized: "Müzik"), symbol: "music.note",
            typicalAmount: 149.99),
        .init(
            name: "iCloud+", group: String(localized: "Bulut"), symbol: "icloud",
            typicalAmount: 79.99),
        .init(
            name: "Google One", group: String(localized: "Bulut"), symbol: "externaldrive",
            typicalAmount: 69.99),
        .init(
            name: "Turkcell", group: String(localized: "İletişim"),
            symbol: "antenna.radiowaves.left.and.right",
            typicalAmount: 450),
        .init(
            name: "Türk Telekom", group: String(localized: "İletişim"), symbol: "phone",
            typicalAmount: 420),
        .init(
            name: "Superonline", group: String(localized: "İletişim"), symbol: "wifi",
            typicalAmount: 449),
        .init(
            name: String(localized: "Elektrik"), group: String(localized: "Faturalar"),
            symbol: "bolt", typicalAmount: 1_240),
        .init(
            name: String(localized: "Doğalgaz"), group: String(localized: "Faturalar"),
            symbol: "flame", typicalAmount: 1_870),
        .init(
            name: String(localized: "Su"), group: String(localized: "Faturalar"), symbol: "drop",
            typicalAmount: 380),
        .init(
            name: String(localized: "Aidat"), group: String(localized: "Faturalar"),
            symbol: "building.2", typicalAmount: 1_500),
    ]
}

struct CardStatement: Identifiable, Hashable {
    var id = UUID()
    var bank: String
    var amount: Decimal
    var due: Date
}

/// A shared savings goal; the monthly amount is derived from the target date.
struct SavingsGoal: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var symbol: String
    var saved: Decimal
    var target: Decimal
    var deadline: Date
    var ratio: Double {
        target > 0 ? NSDecimalNumber(decimal: saved / target).doubleValue : 0
    }
    var isPastDeadline: Bool { deadline < Calendar.current.startOfDay(for: .now) }
    /// Nothing once the date has passed: a new one has to be chosen first.
    var monthlyNeeded: Decimal { needed(contributed: 0) }

    /// What this month still asks for when `contributed` of `saved` was put aside in it.
    func needed(contributed: Decimal) -> Decimal {
        guard !isPastDeadline else { return 0 }
        // Round partial months up so the monthly amount is never understated.
        let days = Calendar.current.dateComponents([.day], from: .now, to: deadline).day ?? 30
        let months = max(1, Int((Double(days) / 30.44).rounded(.up)))
        return max(0, max(0, target - saved + contributed) / Decimal(months) - contributed)
    }
}

/// Money one member paid another to even out shared spending. Not spending.
struct SettlementPayment: Identifiable, Hashable {
    var id = UUID()
    var from: Member
    var to: Member
    var amount: Decimal
    var date: Date
}

struct UpcomingPayment: Identifiable, Hashable {
    var id = UUID()
    var title: String
    var amount: Decimal
    var due: Date
    var symbol: String
    /// The payment after an overdue one, so that it is still announced in time.
    var following: Date?

    func isOverdue(on today: Date) -> Bool { due < Calendar.current.startOfDay(for: today) }

    func dueText(on today: Date) -> String { Self.dueText(due, on: today) }

    /// "Yarın · 25 Aralık"; the one wording for every list of payments.
    static func dueText(_ due: Date, on today: Date) -> String {
        let calendar = Calendar.current
        let days =
            calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: today), to: calendar.startOfDay(for: due)
            ).day ?? 0
        let when =
            switch days {
            case ..<0: String(localized: "Gecikti")
            case 0: String(localized: "Bugün")
            case 1: String(localized: "Yarın")
            default: String(localized: "\(days) gün sonra")
            }
        return "\(when) · \(due.formatted(.dateTime.day().month(.wide)))"
    }
}

struct Reminder: Identifiable, Hashable {
    var id = UUID()
    var title: String
    var detail: String
    var due: Date
    var symbol: String
}
