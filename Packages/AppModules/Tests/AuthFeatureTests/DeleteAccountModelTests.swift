import Core
import Foundation
import Testing

@testable import AuthFeature

@MainActor
@Suite("Delete account model", .timeLimit(.minutes(1)))
struct DeleteAccountModelTests {
    let service = FakeAuthService()

    @Test func anEmailAccountIsDeletedDirectly() async {
        var deleted = false
        let model = DeleteAccountModel(auth: service) { deleted = true }

        await model.delete()

        #expect(deleted)
        #expect(await service.deletionCodes == [nil])
    }

    @Test func anAppleAccountIsConfirmedFirst() async {
        await service.setDeletionResults([.failure(.appleConfirmationRequired), .success(())])
        var deleted = false
        let model = DeleteAccountModel(auth: service) { deleted = true }

        await model.delete()
        #expect(model.needsApple)
        #expect(model.error == nil)
        #expect(!deleted)

        await model.delete(appleAuthorizationCode: Data("code".utf8))
        #expect(deleted)
        #expect(await service.deletionCodes == [nil, "code"])
    }

    @Test(arguments: [
        AccountDeletionError.ownerMustTransfer, .appleConfirmationFailed, .offline, .unexpected,
    ])
    func aRefusalKeepsTheAccountAndSaysWhy(_ error: AccountDeletionError) async {
        await service.setDeletionResults([.failure(error)])
        var deleted = false
        let model = DeleteAccountModel(auth: service) { deleted = true }

        await model.delete()

        #expect(model.error == error)
        #expect(!model.isDeleting)
        #expect(!deleted)
    }
}
