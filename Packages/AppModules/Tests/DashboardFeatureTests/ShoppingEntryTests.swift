import Core
import Foundation
import Testing

@testable import DashboardFeature

@MainActor
struct ShoppingEntryTests {
    let store = HouseholdStore(AccountTests.household())

    private var lines: [String] {
        store.shopping.map { [$0.quantity, $0.name].filter { !$0.isEmpty }.joined(separator: " ") }
    }

    private func milk(unit: String = "litre") -> StockItem {
        StockItem(name: "Süt", quantity: 0, unit: unit, minimum: 1, place: "", symbol: "cup")
    }

    // MARK: Several items in one line

    @Test(arguments: [
        ("ekmek, peynir, 2 elma", ["Ekmek", "Peynir", "2 Elma"]),
        ("ekmek\npeynir\r\n2 elma\n", ["Ekmek", "Peynir", "2 Elma"]),
        ("ekmek,2 elma", ["Ekmek", "2 Elma"]),
        ("1,5 litre süt, ekmek", ["1,5 litre Süt", "Ekmek"]),
        ("1,5 litre süt", ["1,5 litre Süt"]),
        ("tuz ve karabiber", ["Tuz ve karabiber"]),
        (" , ekmek,, ", ["Ekmek"]),
    ])
    func aLineIsSplitIntoItems(line: String, expected: [String]) {
        store.addToList(line: line)
        #expect(lines == expected)
    }

    // MARK: Already waiting

    @Test(arguments: [
        ("süt", "SÜT", ["Süt"]),
        ("2 elma", "3 elma", ["5 Elma"]),
        ("2 litre süt", "1 Litre süt", ["3 litre Süt"]),
        ("1,5 litre süt", "1 litre süt", ["2,5 litre Süt"]),
        ("0.5 kg elma", "0.5 kg elma", ["1 kg Elma"]),
        ("2 elma", "elma", ["2 Elma"]),
        ("elma", "2 elma", ["2 Elma"]),
        ("2 elma", "1 kg elma", ["1 kg Elma"]),
        // A dot before three digits groups thousands in Turkish, so this is no 1 gram.
        ("1.000 g un", "500 g un", ["500 g Un"]),
    ])
    func aWaitingProductIsNotListedTwice(first: String, second: String, expected: [String]) {
        store.addToList(line: first)
        store.addToList(line: second)
        #expect(lines == expected)
    }

    /// The list is shared, and the others may read another language.
    @Test func aStockItemIsListedWithItsStoredUnit() {
        let item = StockItem(
            name: "Pil", quantity: 0, unit: "adet", minimum: 2, place: "Ev", symbol: "bolt")
        store.addToList(item)
        #expect(store.shopping.map(\.quantity) == ["1 adet"])
    }

    /// Without the app's catalog a built-in unit reads as its Turkish name, so this checks that
    /// nothing is lost on the way to the screen.
    @Test(arguments: ["2 litre", "1,5 kg", "1 demet", "15'li", "500 g", ""])
    func aShownQuantityKeepsWhatWasWritten(quantity: String) {
        #expect(quantity.localizedQuantity == quantity)
    }

    @Test func theSameProductTwiceInOneLineIsOneEntry() {
        store.addToList(line: "2 elma, 3 elma")
        #expect(lines == ["5 Elma"])
    }

    @Test func aRepeatedProductIsSentAsACorrection() {
        store.addToList(name: "Süt", quantity: "1 litre", category: Aisle.other.title)
        let before = store.snapshot
        store.addToList(line: "2 litre süt")
        // The aisle somebody chose stays.
        #expect(
            store.snapshot.changes(from: before) == [
                .editListItem(
                    store.shopping[0].id, name: "Süt", quantity: "3 litre",
                    category: Aisle.other.rawValue)
            ])
    }

    @Test func aProductInTheCartIsNotWaiting() {
        store.addToList(line: "süt")
        store.toggleCart(store.shopping[0])
        store.addToList(line: "süt")
        #expect(store.shopping.map(\.isInCart) == [true, false])
    }

    @Test func aUsualProductAlreadyWaitingIsLeftAlone() {
        store.addToList(name: "süt", quantity: "2")
        store.addToList(usual: "Süt")
        #expect(lines == ["2 süt"])
    }

    @Test func undoStillWorksAfterARepeatedProduct() {
        store.addToList(line: "2 elma")
        store.addToList(line: "3 elma")
        store.remove(store.shopping[0])
        store.undoLast()
        #expect(lines == ["5 Elma"])
    }

    // MARK: Confirmation

    @Test func theConfirmationSaysWhatChanged() {
        #expect(store.addToList(line: " , ") == nil)
        #expect(store.addToList(line: "süt") == "Süt eklendi")
        #expect(store.addToList(line: "ekmek, 2 elma, muz") == "3 ürün eklendi")
        #expect(store.addToList(line: "3 elma, 1 elma") == "Elma eklendi")
        #expect(store.addToList(line: "süt") == "Süt zaten listede")
        #expect(store.addToList(line: "süt, muz") == "Ürünler zaten listede")
        #expect(store.addToList(line: "süt, peynir") == "Peynir eklendi")
    }

    // MARK: Stock

    @Test func aTypedStockItemGoesBackToStock() {
        store.stock = [milk()]
        let before = store.snapshot
        store.addToList(line: "2 litre SÜT")
        #expect(store.isOnList(store.stock[0]))
        guard case .addToList(let record) = store.snapshot.changes(from: before).first else {
            Issue.record("Expected a new list entry")
            return
        }
        #expect(record.stockItemId == store.stock[0].id)

        store.toggleCart(store.shopping[0])
        store.finishShopping(addToStock: [store.shopping[0].id], total: 0)
        #expect(store.stock[0].quantity == 2)
        store.undoLast()
        #expect(store.stock[0].quantity == 0)
        #expect(store.shopping.map(\.linkedStockID) == [store.stock[0].id])
    }

    @Test func anAmbiguousStockNameIsNotLinked() {
        store.stock = [milk(), milk(unit: "kutu")]
        store.addToList(line: "süt")
        #expect(store.shopping.map(\.linkedStockID) == [nil])
    }
}
