import Foundation
import Testing

@testable import DashboardFeature

@MainActor
@Suite("App language")
struct AppLanguageTests {
    @Test func aChoiceIsKeptAndCanBeTakenBack() throws {
        let domain = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        // The phone's own languages are not a choice made for the app.
        #expect(AppLanguage.saved(in: defaults, domain: domain) == .system)
        AppLanguage.english.save(in: defaults)
        #expect(AppLanguage.saved(in: defaults, domain: domain) == .english)
        AppLanguage.system.save(in: defaults)
        #expect(AppLanguage.saved(in: defaults, domain: domain) == .system)
    }

    @Test func aChoiceMadeInTheSystemSettingsIsRecognised() throws {
        let domain = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defaults.set(["tr-TR", "en-TR"], forKey: "AppleLanguages")
        #expect(AppLanguage.saved(in: defaults, domain: domain) == .turkish)
    }
}
