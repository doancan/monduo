import Foundation

/// Lira in an amount field: shown like the system's currency style, read forgivingly. The system
/// takes a pasted "12.50" as 1250 where the comma is the decimal mark.
nonisolated struct AmountFormat: ParseableFormatStyle {
    var fractionDigits = 2
    var locale = Locale.autoupdatingCurrent

    func format(_ value: Decimal) -> String {
        let style = Decimal.FormatStyle.Currency(code: "TRY", locale: locale)
            .presentation(.narrow)
        // As `lira` shows money: no decimals for whole amounts, never a single one.
        var whole = Decimal()
        var copy = value
        NSDecimalRound(&whole, &copy, 0, .plain)
        return value.formatted(
            style.precision(.fractionLength(whole == value ? 0 : fractionDigits)))
    }

    var parseStrategy: Strategy { Strategy(locale: locale) }

    func locale(_ locale: Locale) -> AmountFormat {
        AmountFormat(fractionDigits: fractionDigits, locale: locale)
    }

    struct Strategy: ParseStrategy {
        struct Unreadable: Error {}
        var locale: Locale

        /// The marks of the currency style, which can differ from those of plain numbers.
        private var marks: (decimal: Character, grouping: Character) {
            let shown = Decimal(1_234_567.5).formatted(
                Decimal.FormatStyle.Currency(code: "TRY", locale: locale).presentation(.narrow)
                    .precision(.fractionLength(1)))
            let digits = shown.drop { !$0.isNumber }
            let marks = digits.filter { !$0.isNumber && !$0.isWhitespace && !$0.isLetter }
                .filter { !$0.isCurrencySymbol }
            let decimal = marks.last ?? ","
            return (decimal, marks.first.flatMap { $0 == decimal ? nil : $0 } ?? " ")
        }

        /// Typing into "₺1.240" gives "₺1.2400", and deleting "₺1.24": the dot still only groups.
        private func withoutGrouping(_ text: String, decimal: Character) -> String {
            let grouping: Character = decimal == "," ? "." : ","
            let whole = text.prefix { $0 != decimal }
            let rest = text.dropFirst(whole.count)
            // A group mark after the decimal mark: written in another country's style.
            guard !rest.contains(grouping) else { return text }
            // "1250.50" was never grouped, so its dot is a decimal mark.
            let parts = whole.split(separator: grouping, omittingEmptySubsequences: false)
            if parts.count == 2, parts[0].count > 3, parts[1].count < 3, rest.isEmpty {
                return text
            }
            return whole.filter { $0 != grouping } + rest
        }

        /// A separator is the decimal mark when it is the last of two kinds, or stands alone and
        /// is the locale's mark or is not followed by a group of three digits.
        func parse(_ value: String) throws -> Decimal {
            var text = value.uppercased(with: Locale(identifier: "en_US_POSIX"))
            // The field shows the sign, so this is an amount of its own being edited.
            let isShown = text.contains("₺")
            for symbol in ["₺", "TRY", "TL"] {
                text = text.replacingOccurrences(of: symbol, with: "")
            }
            let (decimal, grouping) = marks
            // Spaces and apostrophes only ever group.
            text.removeAll { $0.isWhitespace || "'’".contains($0) }
            if grouping != ".", grouping != "," { text.removeAll { $0 == grouping } }
            let isNegative = text.first == "-" || text.first == "−"
            if isNegative || text.first == "+" { text.removeFirst() }

            // Only the sign is left: the digits were deleted.
            if isShown, text.isEmpty { return 0 }
            if isShown { text = withoutGrouping(text, decimal: decimal) }

            let separators = text.filter { $0 == "." || $0 == "," }
            var mark: Character?
            if let last = separators.last, separators.filter({ $0 == last }).count == 1 {
                let fraction = text.reversed().prefix { $0 != last }.count
                let isMixed = separators.contains { $0 != last }
                if isMixed || last == decimal || fraction != 3 {
                    mark = last
                }
            }
            let parts = text.split(
                separator: mark ?? " ", maxSplits: 1, omittingEmptySubsequences: false)
            let groups = parts[0].split(
                omittingEmptySubsequences: false, whereSeparator: { $0 == "." || $0 == "," })
            let fraction = parts.count > 1 ? parts[1] : ""
            guard groups.count == 1 || (1...3).contains(groups[0].count),
                groups.dropFirst().allSatisfy({ $0.count == 3 }),
                Set(groups.count > 1 ? separators.filter { $0 != mark } : "").count <= 1,
                (groups + [fraction]).joined().allSatisfy({ $0.wholeNumberValue != nil }),
                !groups.joined().isEmpty || !fraction.isEmpty
            else { throw Unreadable() }

            func digits(_ text: some Sequence<Character>) -> String {
                text.compactMap(\.wholeNumberValue).map(String.init).joined()
            }
            let number = "\(digits(groups.joined()))" + ".\(digits(fraction))"
            guard let result = Decimal(string: number, locale: Locale(identifier: "en_US_POSIX"))
            else { throw Unreadable() }
            guard result <= .largestAmount else { throw Unreadable() }
            return isNegative ? -result : result
        }
    }
}

nonisolated extension ParseableFormatStyle where Self == AmountFormat {
    static var lira: AmountFormat { AmountFormat() }
    static func lira(fractionDigits: Int) -> AmountFormat {
        AmountFormat(fractionDigits: fractionDigits)
    }
}
