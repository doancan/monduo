import Core
import Foundation
import UserNotifications

/// Local notifications for payments and warranties. They are planned on the device, so nothing is
/// sent anywhere and no server is involved.
public struct PaymentReminders {
    struct Plan: Equatable {
        let id: String
        let title: String
        let body: String
        /// Local time the notification appears.
        let date: DateComponents
    }

    /// Whether this member wants reminders on this device.
    static let settingKey = "reminders.payments"

    /// iOS keeps at most 64 pending notifications per app.
    private static let limit = 40
    private static let prefix = "monduo.reminder."
    private static let hour = 10

    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            == .denied
    }

    /// One reminder the day before each payment and a week before a warranty ends. Amounts are left
    /// out: a locked phone may lie on the table.
    static func plans(
        payments: [UpcomingPayment], reminders: [Reminder], now: Date = .now
    ) -> [Plan] {
        func plan(_ id: UUID, _ title: String, _ body: String, _ due: Date, daysBefore: Int)
            -> Plan?
        {
            let calendar = Calendar.current
            guard
                let day = calendar.date(
                    byAdding: .day, value: -daysBefore, to: calendar.startOfDay(for: due)),
                let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                date > now
            else { return nil }
            return Plan(
                id: prefix + id.uuidString, title: title, body: body,
                date: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date))
        }
        let upcoming = payments.compactMap {
            plan(
                $0.id, $0.title, String(localized: "Ödeme günü yarın."), $0.following ?? $0.due,
                daysBefore: 1)
        }
        let warranties = reminders.compactMap {
            plan(
                $0.id, $0.title, String(localized: "Garantisi bir hafta sonra bitiyor."), $0.due,
                daysBefore: 7)
        }
        return Array((upcoming + warranties).prefix(limit))
    }

    /// Asks once; afterwards iOS answers from the user's earlier choice.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound])) ?? false
    }

    /// For when nobody is signed in to a household: its payments must not appear on the phone.
    public static func cancelAll() async {
        await replace(with: [])
    }

    /// Replaces everything planned before, so paid or deleted payments are not announced.
    static func replace(with plans: [Plan]) async {
        let center = UNUserNotificationCenter.current()
        // Adding first replaces a plan in place: the app can be suspended at any point here, and
        // must not leave the phone without reminders.
        for plan in plans {
            guard !Task.isCancelled else { return }
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = .default
            try? await center.add(
                UNNotificationRequest(
                    identifier: plan.id, content: content,
                    trigger: UNCalendarNotificationTrigger(
                        dateMatching: plan.date, repeats: false)))
        }
        let current = Set(plans.map(\.id))
        let old = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix(prefix) && !current.contains($0) }
        guard !Task.isCancelled else { return }
        center.removePendingNotificationRequests(withIdentifiers: old)
    }
}
