import Foundation

extension Double {
    /// Axis label in plain words: "0", "500", "12,5 bin", "25 bin" (no ambiguous "B").
    var thousandsLabel: String {
        guard abs(self) >= 1_000 else { return formatted(.number.precision(.fractionLength(0))) }
        let thousands = (self / 1_000).formatted(.number.precision(.fractionLength(0...1)))
        return String(localized: "\(thousands) bin")
    }
}

extension FormatStyle where Self == Decimal.FormatStyle.Currency {
    /// Lira with its own sign: regions outside Turkey would otherwise print "TRY".
    static func lira(digits: Int) -> Self {
        .currency(code: "TRY").presentation(.narrow).precision(.fractionLength(digits))
    }
    static var wholeLira: Self { .lira(digits: 0) }
}

extension FormatStyle where Self == FloatingPointFormatStyle<Double>.Currency {
    static var wholeLira: Self {
        .currency(code: "TRY").presentation(.narrow).precision(.fractionLength(0))
    }
}

extension Decimal {
    /// Money that left the account, with its sign; a refund came back.
    var spentLira: String { self < 0 ? "+\((-self).lira)" : "−\(lira)" }

    /// A balance that can be below zero, with the same minus sign as `spentLira`. The word joiner
    /// keeps the sign on the line of its number.
    var balanceLira: String { self < 0 ? "−\u{2060}\((-self).lira)" : lira }

    /// ₺1.240 for whole amounts, ₺245,90 otherwise: money never shows a single decimal digit.
    var lira: String {
        var rounded = Decimal()
        var copy = self
        NSDecimalRound(&rounded, &copy, 0, .plain)
        let digits = rounded == self ? 0 : 2
        return formatted(.lira(digits: digits))
    }
}
