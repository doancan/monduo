import Foundation
import Testing

@testable import DashboardFeature

@MainActor
@Suite("Bank message parser")
struct BankMessageParserTests {
    @Test func readsAmountMerchantDateAndCategory() throws {
        let result = try #require(
            BankMessageParser.parse(
                "YAPI KREDI: 20.11.2026 14:32 tarihinde MIGROS SANAL MARKET isyerinden 245,90 TL "
                    + "harcama yapilmistir. Kalan limit: 18.420,00 TL"))
        #expect(result.amount == Decimal(string: "245.90"))
        #expect(result.merchant == "Migros Sanal Market")
        #expect(result.category == "Market")
        let date = try #require(result.date)
        #expect(
            Calendar.current.dateComponents([.year, .month, .day], from: date)
                == DateComponents(year: 2026, month: 11, day: 20))
    }

    @Test func skipsTheLimitWhenItComesFirst() throws {
        let result = try #require(
            BankMessageParser.parse(
                "Kullanilabilir limitiniz 18.420,00 TL. OPET isyerinden 1.250,00 TL harcama."))
        #expect(result.amount == 1_250)
    }

    @Test(arguments: [
        "Dogrulama kodunuz 482913. Tutar 250,00 TL", "Sifreniz 1234, 100,00 TL",
        "Bu hafta sonu tum urunlerde indirim!",
    ])
    func ignoresCodesAndAdvertising(_ message: String) {
        #expect(BankMessageParser.parse(message) == nil)
    }

    @Test func aStreetNameIsNotTheSokMarket() throws {
        let result = try #require(
            BankMessageParser.parse("Kartinizla ile SOKAK KAFE isyerinden 90,00 TL harcama"))
        #expect(result.category == nil)
    }

    @Test func readsAnAmountWithoutAThousandsSeparator() throws {
        let result = try #require(BankMessageParser.parse("OPET isyerinden 1250,00 TL harcama"))
        #expect(result.amount == 1_250)
    }

    @Test(arguments: [
        ("MIGROS isyerinden 500,00 TL harcama. SMS iptali icin RET yazin", false),
        ("MIGROS isyerinden 500,00 TL harcama. SMS iptali için RET yazın", false),
        ("500,00 TL tutarindaki isleminiz iptal edildi", true),
        ("MIGROS 500,00 TL IADE", true),
    ])
    func stoppingMessagesIsNotARefund(_ message: String, _ isRefund: Bool) throws {
        #expect(try #require(BankMessageParser.parse(message)).isRefund == isRefund)
    }

    @Test func readsInstalmentsAndRefunds() throws {
        let purchase = try #require(BankMessageParser.parse("900,00 TL 3 taksit **** 1234"))
        #expect(purchase.installmentCount == 3)
        #expect(purchase.cardLast4 == "1234")
        let refund = try #require(BankMessageParser.parse("120,00 TL iade yapildi"))
        #expect(refund.isRefund)
    }

    @Test(arguments: ["ŞİFRENİZ: 123456", "Onay kodu 123456", "DOĞRULAMA KODUNUZ 123456"])
    func passwordsAreNeverReadAsSpending(_ code: String) {
        #expect(BankMessageParser.parse("\(code). MIGROS isyerinden 245,90 TL") == nil)
    }

    @Test(arguments: ["LİMİTİNİZ", "BAKİYENİZ"])
    func aTurkishCapitalIDoesNotHideTheBalance(_ word: String) throws {
        let result = try #require(
            BankMessageParser.parse(
                "KULLANILABİLİR \(word) 18.420,00 TL. OPET isyerinden 1.250,00 TL harcama."))
        #expect(result.amount == 1_250)
    }

    @Test(arguments: [
        "1234 ile biten kartinizdan MIGROS'ta 250,00 TL harcama yapilmistir. Kampanyalarimiz icin tiklayin.",
        "Kartinizdan 250,00 TL tutarinda alisveris yapilmistir. Son odeme tarihi 05.01.2027.",
        "250,00 TL harcama yapilmistir.Kampanya icin tiklayin",
        "250,00 TL harcama yapilmis olup kampanya puaniniz eklendi",
        "250,00 TL tutarindaki isleminiz gerceklesti. 500 TL ve uzeri taksit kampanyasi",
    ]) func aPurchaseWithAnAdvertisementIsStillOne(_ message: String) throws {
        let result = try #require(BankMessageParser.parse(message))
        #expect(result.amount == 250)
    }

    @Test(arguments: [
        "Kampanya: 1.000,00 TL harcama yapildiginda 100,00 TL puan kazanin",
        "500,00 TL ve uzeri harcama yapana 50,00 TL puan. Kampanya icin tiklayin",
        "Hesabiniza 500,00 TL havale islemi gerceklesti, gelen havale tutari hesabinizda.",
    ]) func anOfferOrIncomingMoneyIsNotAPurchase(_ message: String) {
        #expect(BankMessageParser.parse(message) == nil)
    }

    @Test(arguments: [
        ("2026-12-05 tarihinde", [2026, 12, 5]), ("05-12-2026 tarihinde", [2026, 12, 5]),
        ("05/12/26 tarihinde", [2026, 12, 5]), ("05.12.2026-14:30", [2026, 12, 5]),
        ("0850-222-07-24", []), ("0212-22-07-24", []),
        ("45.13.2026", []),
    ]) func onlyARealDateIsRead(_ text: String, _ expected: [Int]) throws {
        let result = try #require(
            BankMessageParser.parse("\(text) MIGROS isyerinden 250,00 TL harcama"))
        let parts = result.date.map {
            Calendar.current.dateComponents([.year, .month, .day], from: $0)
        }
        #expect([parts?.year, parts?.month, parts?.day].compactMap(\.self) == expected)
    }
}
