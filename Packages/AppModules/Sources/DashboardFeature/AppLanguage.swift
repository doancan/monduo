import Foundation

/// The language of the app. Kept where iOS keeps the choice made on the app's page in the system's
/// settings, so both show the same. iOS reads it when the app starts.
enum AppLanguage: String, CaseIterable {
    case system
    case turkish = "tr"
    case english = "en"

    private static let key = "AppleLanguages"

    /// A language is called by its own name, so that people find theirs in any language.
    var title: String {
        switch self {
        case .system: String(localized: "iPhone'un dili")
        case .turkish: "Türkçe"
        case .english: "English"
        }
    }

    /// Looks only at the app's own settings: the plain lookup also finds the phone's languages.
    static func saved(in defaults: UserDefaults = .standard, domain: String?) -> AppLanguage {
        let own = domain.flatMap { defaults.persistentDomain(forName: $0)?[key] as? [String] }
        guard let code = own?.first?.prefix(2) else { return .system }
        return AppLanguage(rawValue: String(code)) ?? .system
    }

    func save(in defaults: UserDefaults = .standard) {
        if self == .system {
            defaults.removeObject(forKey: Self.key)
        } else {
            defaults.set([rawValue], forKey: Self.key)
        }
    }
}
