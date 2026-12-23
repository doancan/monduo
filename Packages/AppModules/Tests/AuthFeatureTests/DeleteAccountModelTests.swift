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

        await model.delete { nil }

        #expect(deleted)
        #expect(await service.deletionCodes == [nil])
    }

    @Test func anAppleAccountIsConfirmedAndDeletedInOneGo() async {
        await service.setDeletionResults([.failure(.appleConfirmationRequired), .success(())])
        var deleted = false
        let model = DeleteAccountModel(auth: service) { deleted = true }

        await model.delete { Data("code".utf8) }

        #expect(deleted)
        #expect(model.error == nil)
        #expect(await service.deletionCodes == [nil, "code"])
    }

    @Test func withoutApplesConfirmationTheAccountIsKeptAndTheMemberIsTold() async {
        struct Closed: Error {}
        await service.setDeletionResults([.failure(.appleConfirmationRequired)])
        var deleted = false
        let model = DeleteAccountModel(auth: service) { deleted = true }

        await model.delete { throw Closed() }

        #expect(!deleted)
        #expect(!model.isDeleting)
        #expect(model.error == .appleConfirmationFailed)
        #expect(await service.deletionCodes == [nil])
    }

    @Test(arguments: [
        AccountDeletionError.ownerMustTransfer, .appleConfirmationFailed, .offline, .unexpected,
    ])
    func aRefusalKeepsTheAccountAndSaysWhy(_ error: AccountDeletionError) async {
        await service.setDeletionResults([.failure(error)])
        var deleted = false
        let model = DeleteAccountModel(auth: service) { deleted = true }

        await model.delete { nil }

        #expect(model.error == error)
        #expect(!model.isDeleting)
        #expect(!deleted)
    }
}
