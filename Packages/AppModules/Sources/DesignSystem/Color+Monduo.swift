import SwiftUI

/// The palette of the chosen theme. Every colour adapts to light, dark and increased contrast; the
/// values come from design/brand/renkler.json and temalar.json. Money and warning colours are the
/// same in every theme, because they carry meaning.
extension Color {
    /// Screen background.
    public static var monduoBackground: Color { themed("Background") }
    /// Cards and grouped rows on `monduoBackground`.
    public static var monduoSurface: Color { themed("Surface") }
    /// Titles and body text.
    public static var monduoPrimaryText: Color { themed("PrimaryText") }
    /// Supporting text.
    public static var monduoSecondaryText: Color { themed("SecondaryText") }
    /// Brand orange for fills and marks only: too light for text on a white background.
    public static var monduoAccent: Color { themed("Accent") }
    /// Readable accent for links and controls. The app's `AccentColor` has the same values.
    public static var monduoAccentText: Color { themed("AccentText") }
    /// Labels on top of an `AccentColor` fill.
    public static var monduoOnAccent: Color { themed("OnAccent") }
    /// Money coming in, or a positive state (saved, in stock).
    public static let monduoIncome = Color("Income", bundle: .module)
    /// Money going out, or an error.
    public static let monduoExpense = Color("Expense", bundle: .module)
    /// Attention without alarm (overdue, low stock, limit close).
    public static let monduoWarning = Color("Warning", bundle: .module)

    /// Reading the theme here makes every view that uses a colour follow a change of theme.
    private static func themed(_ name: String) -> Color {
        AppearanceSettings.shared.theme.color(name)
    }
}

#if canImport(UIKit)
    extension Color {
        /// A colour chosen for light screens, such as a category's, made lighter in dark mode so
        /// that its symbol stands out there too. The light colour stays as it was chosen.
        /// `nonisolated`, because SwiftUI asks for the colour on its rendering thread as well.
        public nonisolated var legibleInDarkMode: Color {
            let chosen = self
            return Color(
                UIColor { traits in
                    UIColor(
                        traits.userInterfaceStyle == .dark
                            ? chosen.mix(with: .white, by: 0.25) : chosen)
                })
        }
    }
#endif
