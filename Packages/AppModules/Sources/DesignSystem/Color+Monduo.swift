import SwiftUI

/// Brand palette. Every colour adapts to light, dark and increased contrast; the values come from
/// design/brand/renkler.json.
extension Color {
    /// Screen background.
    public static let monduoBackground = Color("Background", bundle: .module)
    /// Cards and grouped rows on `monduoBackground`.
    public static let monduoSurface = Color("Surface", bundle: .module)
    /// Titles and body text.
    public static let monduoPrimaryText = Color("PrimaryText", bundle: .module)
    /// Supporting text.
    public static let monduoSecondaryText = Color("SecondaryText", bundle: .module)
    /// Brand orange for fills and marks only: too light for text on a white background.
    public static let monduoAccent = Color("Accent", bundle: .module)
    /// Readable accent for links and controls. The app's `AccentColor` has the same values.
    public static let monduoAccentText = Color("AccentText", bundle: .module)
    /// Labels on top of an `AccentColor` fill.
    public static let monduoOnAccent = Color("OnAccent", bundle: .module)
    /// Money coming in, or a positive state (saved, in stock).
    public static let monduoIncome = Color("Income", bundle: .module)
    /// Money going out, or an error.
    public static let monduoExpense = Color("Expense", bundle: .module)
    /// Attention without alarm (overdue, low stock, limit close).
    public static let monduoWarning = Color("Warning", bundle: .module)
}
