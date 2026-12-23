import Testing

@testable import Core

@Suite("Shopping item draft")
struct ShoppingItemDraftTests {
    @Test func eachDraftGetsItsOwnIdentifier() throws {
        let name = try ShoppingItemName("Süt")
        #expect(ShoppingItemDraft(name: name).id != ShoppingItemDraft(name: name).id)
    }
}
