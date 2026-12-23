import Testing

@testable import Monduo

@Suite("App configuration")
struct AppConfigurationTests {
    @Test func readsTheBackendFromInfoPlistValues() throws {
        let configuration = try AppConfiguration(infoDictionary: [
            "MonduoSupabaseURL": "https://abc.supabase.co",
            "MonduoSupabasePublishableKey": "sb_publishable_x",
        ])
        #expect(configuration.backend.url.absoluteString == "https://abc.supabase.co")
    }

    @Test func missingValuesAreReported() {
        #expect(throws: AppConfiguration.Invalid.missing("MonduoSupabaseURL")) {
            try AppConfiguration(infoDictionary: ["MonduoSupabasePublishableKey": "k"])
        }
    }

    @Test func emptyBuildSettingsCountAsMissing() {
        #expect(throws: AppConfiguration.Invalid.missing("MonduoSupabaseURL")) {
            try AppConfiguration(infoDictionary: [
                "MonduoSupabaseURL": "", "MonduoSupabasePublishableKey": "k",
            ])
        }
    }

    @Test func anInsecureURLIsRejected() {
        #expect(throws: AppConfiguration.Invalid.insecureURL) {
            try AppConfiguration(infoDictionary: [
                "MonduoSupabaseURL": "http://abc.supabase.co",
                "MonduoSupabasePublishableKey": "k",
            ])
        }
    }
}
