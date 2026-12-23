import Core
import Foundation

extension Aisle {
    /// Words that give away where a product is shelved, folded for searching. The first match wins:
    /// "zeytinyağı" is pantry before "zeytin" makes it breakfast.
    private static let words: [(aisle: Aisle, words: [String])] = [
        (
            .personalCare,
            [
                "sampuan", "dis macunu", "dis fircasi", "krem", "deodorant", "tiras", "pamuk",
                "bebek bezi", "islak mendil", "hijyenik ped", "sac", "shampoo", "toothpaste",
                "toothbrush", "diaper", "razor", "cotton",
            ]
        ),
        (
            .cleaning,
            [
                "deterjan", "camasir suyu", "yumusatici", "sunger", "cop torbasi", "tuvalet kagidi",
                "kagit havlu", "bulasik", "temizleyici", "pecete", "detergent", "bleach", "sponge",
                "toilet paper", "paper towel", "trash bag", "napkin",
            ]
        ),
        (
            .bakery,
            [
                "ekmek", "simit", "pogaca", "borek", "kek", "lavas", "bazlama", "yufka", "bread",
                "bagel", "cake",
            ]
        ),
        (
            .pantry,
            [
                "makarna", "pirinc", "bulgur", "mercimek", "nohut", "fasulye", "un", "seker", "tuz",
                "yag", "zeytinyagi", "salca", "cay", "kahve", "baharat", "sirke", "konserve",
                "cikolata", "biskuvi", "su", "tavuk", "kiyma", "et", "balik", "pasta", "rice",
                "flour", "sugar", "salt",
                "oil", "olive oil", "tea", "coffee", "water", "chicken", "beef", "fish",
                "chocolate",
            ]
        ),
        (
            .dairy,
            [
                "sut", "yogurt", "peynir", "yumurta", "tereyagi", "ayran", "kefir", "kaymak",
                "zeytin", "bal", "recel", "sucuk", "salam", "milk", "yoghurt", "cheese", "egg",
                "butter", "olives", "honey", "jam",
            ]
        ),
        (
            .produce,
            [
                "domates", "salatalik", "biber", "patlican", "patates", "sogan", "sarimsak",
                "limon",
                "elma", "muz", "portakal", "mandalina", "uzum", "cilek", "karpuz", "kavun", "marul",
                "maydanoz", "havuc", "ispanak", "kabak", "avokado", "armut", "kiraz", "mantar",
                "dereotu", "nane", "roka", "tomato", "potato", "onion", "garlic", "lemon", "apple",
                "banana", "orange", "carrot", "cucumber", "lettuce", "grape", "mushroom",
            ]
        ),
    ]

    /// The likely aisle of a product by its name; `.other` when nothing matches. Whole words are
    /// compared at their beginning, so "un" does not match "sabun".
    static func guess(_ name: String) -> Aisle {
        let key = " " + name.searchKey
        for (aisle, words) in words {
            for word in words {
                // Short words must match entirely: "su" is water, "sucuk" is not.
                let needle = word.count <= 3 ? " \(word) " : " \(word)"
                if (key + " ").contains(needle) { return aisle }
            }
        }
        return .other
    }
}

extension ShoppingEntry {
    /// How many units "2 litre" or "3'lü" puts into stock; 1 when no number leads the text.
    var boughtCount: Int {
        let digits = quantity.prefix { $0.isNumber }
        // "500 g" is one package, not 500 of them.
        let unit = quantity.dropFirst(digits.count).trimmingCharacters(in: .whitespaces)
        guard let count = Int(digits), (1...99).contains(count), unit != "g", unit != "ml" else {
            return 1
        }
        return count
    }
}

extension HouseholdStore {
    /// Adds what was typed, e.g. "2 litre süt, ekmek": every item gets its amount split off and its
    /// aisle guessed. Returns what to tell the member, or nil when nothing was typed.
    @discardableResult
    func addToList(line: String) -> String? {
        var typed: [String] = []
        var changed: [String] = []
        for item in Self.items(in: line) {
            let (quantity, name) = Self.split(item)
            let before = shopping
            addToList(name: name, quantity: quantity, category: Aisle.guess(name).title)
            typed.append(name)
            if shopping != before { changed.append(name) }
        }
        return Self.confirmation(typed: typed.uniqued(), changed: changed.uniqued())
    }

    private static func confirmation(typed: [String], changed: [String]) -> String? {
        switch (typed.count, changed.count) {
        case (0, _): nil
        case (1, 0): String(localized: "\(typed[0]) zaten listede")
        case (_, 0): String(localized: "Ürünler zaten listede")
        case (_, 1): String(localized: "\(changed[0]) eklendi")
        default: String(localized: "\(changed.count) ürün eklendi")
        }
    }

    /// Items are separated by line breaks and commas, except for the comma inside "1,5".
    private static func items(in line: String) -> [String] {
        // "kıyma ve 2 kg domates" is two items, "tuz ve karabiber" can be one.
        let line = line.replacing(/\s+ve\s+(?=\d)/, with: "\n")
        let characters = Array(line)
        var items = [""]
        for (index, character) in characters.enumerated() {
            let isDecimalComma =
                index > 0 && index + 1 < characters.count
                && characters[index - 1].isNumber && characters[index + 1].isNumber
            if character.isNewline || (character == "," && !isDecimalComma) {
                items.append("")
            } else {
                items[items.count - 1].append(character)
            }
        }
        return items.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// The sum when both amounts are in the same unit, otherwise the one typed last.
    static func combined(_ quantity: String, adding added: String) -> String {
        guard !added.isEmpty else { return quantity }
        guard let old = amount(in: quantity), let new = amount(in: added),
            canonical(old.unit) == canonical(new.unit)
        else { return added }
        var sum = "\(old.value + new.value)"
        if !(quantity + added).contains(".") { sum = sum.replacing(".", with: ",") }
        return old.unit.isEmpty ? sum : "\(sum) \(old.unit)"
    }

    /// "kilo" and "kg" are one unit when amounts are added up.
    private static func canonical(_ unit: String) -> String {
        switch unit.searchKey {
        case "kilo": "kg"
        case "lt", "l", "liter", "liters", "litres": "litre"
        case "gr", "gram": "g"
        case let other: other
        }
    }

    /// "1,5 litre" → 1.5 and "litre". Three digits after the separator are not read as a fraction,
    /// because "1.000 g" is a thousand in Turkish.
    private static func amount(in quantity: String) -> (value: Decimal, unit: String)? {
        guard let match = quantity.wholeMatch(of: /(\d{1,6}(?:[.,]\d{1,2})?)(?:\s+(\D+))?/),
            let value = Decimal(string: String(match.1).replacing(",", with: "."))
        else { return nil }
        return (value, match.2.map(String.init) ?? "")
    }

    private static let units: Set<String> = [
        "adet", "litre", "lt", "l", "kg", "kilo", "g", "gr", "gram", "ml", "paket", "kutu", "sise",
        "rulo", "liter", "liters", "litres", "pack", "packs", "box", "boxes", "bottle", "bottles",
        "can", "cans", "lb", "oz", "demet", "koli", "tane", "kavanoz", "dilim",
    ]

    /// "2 litre süt" → "2 litre" and "Süt"; a line without a leading number is all name.
    static func split(_ line: String) -> (quantity: String, name: String) {
        var words = line.split(separator: " ").map(String.init)
        // "yarım kilo kıyma" is an amount, "yarım ekmek" is half a loaf.
        if words.count > 2, words[0].searchKey == "yarim", units.contains(words[1].searchKey) {
            words[0] = "0,5"
        }
        func capitalized(_ words: some Sequence<String>) -> String {
            let text = words.joined(separator: " ")
            return text.prefix(1).uppercased(with: .current) + text.dropFirst()
        }
        guard words.count > 1, let first = words.first,
            Double(first.replacingOccurrences(of: ",", with: ".")) != nil
        else { return ("", capitalized(words)) }
        if words.count > 2, units.contains(words[1].searchKey) {
            return ("\(first) \(words[1])", capitalized(words.dropFirst(2)))
        }
        return (first, capitalized(words.dropFirst()))
    }
}
