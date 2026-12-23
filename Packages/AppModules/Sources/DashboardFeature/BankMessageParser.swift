import Core
import Foundation

/// Reads a Turkish bank's card-spending SMS on the device: amount, merchant, date, category guess,
/// refund, instalments and the card's last four digits. Nothing leaves the phone.
/// Heuristics for the common wording; per-bank formats come with FR-073.
enum BankMessageParser {
    struct Result: Equatable {
        var amount: Decimal
        var merchant: String?
        var date: Date?
        var category: String?
        var isRefund = false
        var installmentCount: Int?
        var cardLast4: String?
    }

    private static let categoryKeywords: [(String, Set<String>)] = [
        (
            "Market",
            ["MIGROS", "A101", "BIM", "SOK", "CARREFOUR", "CARREFOURSA", "MACROCENTER", "FILE"]
        ),
        ("Ulaşım", ["SHELL", "OPET", "BP", "PETROL", "TOTAL", "MARTI", "UBER"]),
        ("Faturalar", ["ENERJISA", "IGDAS", "TURKCELL", "VODAFONE", "TELEKOM", "SUPERONLINE"]),
        ("Sağlık", ["ECZANE", "HASTANE"]),
        ("Eğlence", ["SINEMA", "NETFLIX", "SPOTIFY", "BILET"]),
    ]

    static func parse(_ message: String) -> Result? {
        let upper = message.uppercased(with: Locale(identifier: "en_US_POSIX"))

        // One-time passwords are never expenses and must not be stored, even if they mention an amount.
        let key = message.searchKey
        guard !["sifre", "dogrulama", "kodunuz", "onay kod"].contains(where: key.contains) else {
            return nil
        }

        guard !isAboutSomethingElse(key), let amount = spendingAmount(in: message) else {
            return nil
        }

        let merchant = message.firstMatch(
            of: /(?:tarihinde|ile)\s+(.+?)\s+(?:isyerinden|işyerinden)/
        )
        // Bank SMS text is ASCII upper case ("MIGROS"); Turkish casing would turn I into ı.
        .map { String($0.1).capitalized(with: Locale(identifier: "en_US_POSIX")) }

        var date: Date?
        if let match = message.firstMatch(of: /(\d{2})([.\/-])(\d{2})([.\/-])(\d{2,4})/),
            match.2 == match.4,
            let day = Int(match.1), let month = Int(match.3), var year = Int(match.5)
        {
            if year < 100 { year += 2000 }
            date = Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
        }

        // Whole words of the merchant only: "SOKAK" must not match the SOK market.
        let words = Set(
            (merchant ?? "").uppercased(with: Locale(identifier: "en_US_POSIX"))
                .split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let category = categoryKeywords.first { _, keywords in !keywords.isDisjoint(with: words) }?
            .0

        // The search key, because "TAKSİT" does not match "taksit" in a case-insensitive search.
        let installments = key.firstMatch(of: /(\d{1,2})\s*taksit/).flatMap { Int($0.1) }
        let card = message.firstMatch(of: /\*{2,}[\s*]*(\d{4})/).map { String($0.1) }
        // "SMS iptali için …" is how to stop the messages, not a cancelled purchase.
        let isRefund = upper.contains(/[Iİ](ADE|PTAL)\p{L}*(?!\p{L}|\s+[Iİ][CÇ][Iİ]N)/)

        return Result(
            amount: amount, merchant: merchant, date: date, category: category, isRefund: isRefund,
            installmentCount: installments.flatMap { $0 > 1 ? $0 : nil }, cardLast4: card)
    }

    /// Offers, money coming in and card statements also name amounts. Each is told apart only when
    /// the message does not also speak of a shop, so a purchase with an advertisement stays.
    private static func isAboutSomethingElse(_ key: String) -> Bool {
        func has(_ words: [String]) -> Bool { words.contains(where: key.contains) }
        guard !has(["isyerin"]) else { return false }
        if has(["kampanya", "ve uzeri"]) { return true }
        if has(["gelmistir", "gelen havale", "gelen eft", "gelen fast"]) { return true }
        return has(["son odeme tarihi", "ekstre borc"])
    }

    /// The first TL amount that is not a limit or balance ("Kullanılabilir limitiniz 18.420,00 TL").
    private static func spendingAmount(in message: String) -> Decimal? {
        for match in message.matches(of: /(\d+(?:\.\d{3})*,\d{2})\s*(?:TL|TRY)/) {
            let before = message[message.startIndex..<match.range.lowerBound].suffix(30)
            let key = String(before).searchKey
            if key.contains("limit") || key.contains("bakiye") { continue }
            let digits = String(match.1).replacingOccurrences(of: ".", with: "")
                .replacingOccurrences(of: ",", with: ".")
            if let value = Decimal(string: digits) { return value }
        }
        return nil
    }
}
