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
}
