import Foundation
import Observation
import SwiftUI

/// A set of colours for backgrounds, text and controls.
public enum MonduoTheme: String, CaseIterable, Sendable {
    /// The brand's own petrol and orange.
    case monduo
    case ocean, forest, plum, graphite

    public var title: String {
        switch self {
        case .monduo: String(localized: "theme.monduo", bundle: .module)
        case .ocean: String(localized: "theme.ocean", bundle: .module)
        case .forest: String(localized: "theme.forest", bundle: .module)
        case .plum: String(localized: "theme.plum", bundle: .module)
        case .graphite: String(localized: "theme.graphite", bundle: .module)
        }
    }

    /// Fill colour that stands for the theme where one is chosen.
    public var sample: Color { color("Accent") }

    func color(_ name: String) -> Color {
        // The brand palette lies at the top of its catalog, the others in a folder each.
        Color(self == .monduo ? name : "\(rawValue.capitalized)/\(name)", bundle: .module)
    }
}

/// Light or dark, or whatever the phone uses.
public enum AppearanceMode: String, CaseIterable, Sendable {
    case system, light, dark

    public var title: String {
        switch self {
        case .system: String(localized: "appearance.system", bundle: .module)
        case .light: String(localized: "appearance.light", bundle: .module)
        case .dark: String(localized: "appearance.dark", bundle: .module)
        }
    }
}

/// How the app looks on this phone. The one owner of the choice; kept across launches.
@Observable
public final class AppearanceSettings {
    public static let shared = AppearanceSettings(defaults: .standard)

    public var theme: MonduoTheme {
        didSet { defaults.set(theme.rawValue, forKey: Self.themeKey) }
    }
    public var mode: AppearanceMode {
        didSet { defaults.set(mode.rawValue, forKey: Self.modeKey) }
    }

    private static let themeKey = "appearance.theme"
    private static let modeKey = "appearance.mode"
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        theme = defaults.string(forKey: Self.themeKey).flatMap(MonduoTheme.init) ?? .monduo
        mode = defaults.string(forKey: Self.modeKey).flatMap(AppearanceMode.init) ?? .system
    }
}

extension View {
    /// Applies the chosen theme and mode to everything below, sheets included.
    public func monduoAppearance() -> some View { modifier(AppliedAppearance()) }

    /// For charts and menu pickers: they keep the colours they were first drawn with, so they are
    /// built again when the theme changes. The tint is set here because an open sheet does not
    /// receive a new one from the screen below.
    public func redrawnOnThemeChange() -> some View {
        tint(Color.monduoAccentText).id(AppearanceSettings.shared.theme)
    }
}

private struct AppliedAppearance: ViewModifier {
    private let settings = AppearanceSettings.shared

    func body(content: Content) -> some View {
        content
            .tint(Color.monduoAccentText)
            #if os(iOS)
                // On the window: `preferredColorScheme(nil)` does not bring open sheets back to the
                // system's appearance.
                .onChange(of: settings.mode, initial: true) { _, mode in
                    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                        for window in scene.windows {
                            window.overrideUserInterfaceStyle = mode.interfaceStyle
                        }
                    }
                }
            #endif
    }
}

#if os(iOS)
    extension AppearanceMode {
        fileprivate var interfaceStyle: UIUserInterfaceStyle {
            switch self {
            case .system: .unspecified
            case .light: .light
            case .dark: .dark
            }
        }
    }
#endif
