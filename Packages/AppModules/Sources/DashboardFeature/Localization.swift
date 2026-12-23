import Foundation

// The Turkish text is the key; the translations are in App/Localizable.xcstrings, because text in a
// view is looked up in the app itself.

extension RawRepresentable where RawValue == String {
    /// The title of a choice whose raw value is its Turkish name.
    var localizedTitle: String { String(localized: String.LocalizationValue(rawValue)) }
}

extension String {
    /// Categories and units that every household starts with are stored under their Turkish names.
    private static let builtIn: Set<String> = [
        "Eğlence", "Ev", "Faturalar", "Market", "Sağlık", "Ulaşım", "Diğer",
        "Okul", "Çocuk", "Kira", "Kredi", "Evcil hayvan", "Giyim", "Bağış",
        "adet", "paket", "kutu", "şişe", "litre", "kg", "rulo",
    ]

    /// Translates a built-in name; what people typed themselves stays as it is.
    var localizedIfBuiltIn: String {
        Self.builtIn.contains(self) ? String(localized: String.LocalizationValue(self)) : self
    }

    /// A count with its unit in the shown language, such as "1 pc" or "2 pcs".
    static func counted(_ count: Int, unit: String) -> String {
        switch unit {
        case "adet": String(localized: "\(count) adet")
        case "paket": String(localized: "\(count) paket")
        case "kutu": String(localized: "\(count) kutu")
        case "şişe": String(localized: "\(count) şişe")
        case "litre": String(localized: "\(count) litre")
        case "kg": String(localized: "\(count) kg")
        case "rulo": String(localized: "\(count) rulo")
        default: "\(count) \(unit)"
        }
    }

    /// A stored quantity such as "2 litre" with its built-in unit in the shown language. The list
    /// is shared, so it keeps what was written; only the display is translated.
    var localizedQuantity: String {
        guard let match = wholeMatch(of: /(\d{1,6}(?:[.,]\d{1,2})?) (.+)/) else { return self }
        let (number, unit) = (String(match.1), String(match.2))
        if let count = Int(number) { return .counted(count, unit: unit) }
        return "\(number) \(unit.localizedIfBuiltIn)"
    }
}
