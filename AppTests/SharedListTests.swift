import Foundation
import Testing

@testable import DashboardFeature

/// Runs inside the app, where the string catalog is, unlike the module tests.
@MainActor
@Suite("Shared list language")
struct SharedListTests {
    @Test func aUnitIsSharedAsStoredWhateverTheLanguageShown() throws {
        let store = HouseholdStore.sample()
        store.shopping = []
        let item = try #require(store.stock.first { $0.unit == "adet" })
        store.addToList(item)
        #expect(store.shopping.map(\.quantity) == ["1 adet"])
    }

    @Test func countsReadNaturallyInTheShownLanguage() {
        let english = Bundle.main.preferredLocalizations.first == "en"
        #expect("1 adet".localizedQuantity == (english ? "1 pc" : "1 adet"))
        #expect("2 şişe".localizedQuantity == (english ? "2 bottles" : "2 şişe"))
    }
}
