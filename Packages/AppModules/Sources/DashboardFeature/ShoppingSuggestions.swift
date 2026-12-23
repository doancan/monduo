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
    /// Adds what was typed, e.g. "2 litre süt": the amount is split off and the aisle guessed.
    func addToList(line: String) {
        let (quantity, name) = Self.split(line)
        addToList(name: name, quantity: quantity, category: Aisle.guess(name).title)
    }

    private static let units: Set<String> = [
        "adet", "litre", "lt", "l", "kg", "kilo", "g", "gr", "gram", "ml", "paket", "kutu", "sise",
        "rulo", "liter", "liters", "litres", "pack", "packs", "box", "boxes", "bottle", "bottles",
        "can", "cans", "lb", "oz", "demet", "koli", "tane", "kavanoz", "dilim",
    ]

    /// "2 litre süt" → "2 litre" and "Süt"; a line without a leading number is all name.
    static func split(_ line: String) -> (quantity: String, name: String) {
        let words = line.split(separator: " ").map(String.init)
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
