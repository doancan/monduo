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

    /// A shown amount keeps its grouping while it is edited, wherever that leaves the dots.
    @Test(arguments: [
        ("₺1.2400", "12400"), ("₺1.24", "124"), ("₺21.00", "2100"), ("₺1.00", "100"),
        ("₺1.2400,50", "12400.5"), ("₺1.240,5", "1240.5"), ("-₺1.24", "-124"),
        ("₺1.240.0000", "12400000"), ("₺1250.50", "1250.5"), ("₺1255.000", "1255000"),
    ])
    func editingAShownAmountMovesNoDecimal(_ text: String, _ expected: String) throws {
        #expect(try turkish.parseStrategy.parse(text) == Decimal(string: expected))
    }

    @Test(arguments: [("₺1,2400", "12400"), ("₺12.50", "12.5"), ("₺1,24", "124")])
    func editingUnderEnglishFormatting(_ text: String, _ expected: String) throws {
        #expect(try english.parseStrategy.parse(text) == Decimal(string: expected))
    }

    @Test(arguments: ["", "TL", "on iki", "12a", "1.25.00", "1.2,5.0"])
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

    /// A region can group and point differently from its language, and money from numbers.
    @Test(arguments: ["tr_TR", "en_US", "tr_CH", "en_CH", "en_IN", "de_CH", "fr_FR"])
    func aShownAmountIsReadAndEditedInEveryRegion(_ region: String) throws {
        let format = AmountFormat(locale: Locale(identifier: region))
        for text in ["1250", "123456.5", "1234567", "12.5", "-1250"] {
            let value = try #require(Decimal(string: text))
            #expect(try format.parseStrategy.parse(format.format(value)) == value, "\(region)")
        }
        let shown = format.format(1_250)
        let end = try #require(shown.lastIndex { $0.isNumber })
        var longer = shown
        longer.insert("0", at: shown.index(after: end))
        #expect(try format.parseStrategy.parse(longer) == 12_500, "\(longer)")
        var shorter = shown
        shorter.remove(at: end)
        #expect(try format.parseStrategy.parse(shorter) == 125, "\(shorter)")
    }

    /// Only the sign is left of "₺8.000" once its digits are deleted. Unread, the field would keep
    /// the last amount it understood: ₺8.
    @Test func anAmountWhoseDigitsWereDeletedIsZero() throws {
        #expect(try turkish.parseStrategy.parse("₺") == 0)
        #expect(try turkish.parseStrategy.parse("₺ ") == 0)
    }

    /// A larger amount would be saved as another one.
    @Test func anAmountThatCannotBeSavedIsRefused() throws {
        #expect(try turkish.parseStrategy.parse("999.999.999,99") == .largestAmount)
        #expect(throws: (any Error).self) {
            try turkish.parseStrategy.parse("1.000.000.000")
        }
    }
}
