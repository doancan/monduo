import AppIntents
import DashboardFeature

/// Both intents only open the entry form: saving stays in the app, behind its lock.
struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Harcama ekle"
    static let description = IntentDescription("Monduo'yu yeni harcama ekranında açar.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = .expense
        return .result()
    }
}

struct AddToListIntent: AppIntent {
    static let title: LocalizedStringResource = "Listeye ekle"
    static let description = IntentDescription(
        "Monduo'yu alışveriş listesine ekleme ekranında açar.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = .shopping
        return .result()
    }
}

struct MonduoShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddExpenseIntent(),
            phrases: [
                "\(.applicationName) harcama ekle",
                "\(.applicationName) ile harcama ekle",
            ],
            shortTitle: "Harcama ekle", systemImageName: "turkishlirasign.circle")
        AppShortcut(
            intent: AddToListIntent(),
            phrases: [
                "\(.applicationName) listeye ekle",
                "\(.applicationName) alışveriş listesine ekle",
            ],
            shortTitle: "Listeye ekle", systemImageName: "cart.badge.plus")
    }
}
