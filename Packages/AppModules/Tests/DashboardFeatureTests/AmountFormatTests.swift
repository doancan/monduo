import Foundation
import Testing

@testable import DashboardFeature

@Suite("Amount fields")
struct AmountFormatTests {
    let turkish = AmountFormat(locale: Locale(identifier: "tr_TR"))
    let english = AmountFormat(locale: Locale(identifier: "en_US"))

    @Test(arguments: [
        ("12.50", "12.5"), ("12,50", "12.5"), ("₺12,50", "12.5"), ("12,5 TL", "12.5"),
        ("1.250,00", "1250"), ("1,250.00", "1250"), ("1.250", "1250"), ("1.250.000", "1250000"),
        ("1,250", "1.25"), ("-₺45", "-45"), ("0.500", "500"),
    ])
    func pastedUnderTurkishFormatting(_ text: String, _ expected: String) throws {
        #expect(try turkish.parseStrategy.parse(text) == Decimal(string: expected))
    }

    @Test(arguments: [("12.50", "12.5"), ("1,250", "1250"), ("1.250", "1.25")])
    func theLocaleDecidesWhatIsAmbiguous(_ text: String, _ expected: String) throws {
        #expect(try english.parseStrategy.parse(text) == Decimal(string: expected))
    }

    @Test(arguments: ["", "₺", "on iki", "12a", "1.25.00", "1.2,5.0"])
    func nonsenseIsNotAnAmount(_ text: String) {
        #expect(throws: (any Error).self) { try turkish.parseStrategy.parse(text) }
    }

    @Test func moneyNeverShowsASingleDecimal() {
        #expect(turkish.format(12.5).hasSuffix("12,50"))
        #expect(turkish.format(1_250).hasSuffix("1.250"))
    }

    @Test(arguments: ["0", "12.5", "1250", "-45.99"])
    func whatIsShownReadsBack(_ text: String) throws {
        let value = try #require(Decimal(string: text))
        #expect(try turkish.parseStrategy.parse(turkish.format(value)) == value)
    }
}
