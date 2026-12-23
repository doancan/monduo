import Core
import Foundation
import SwiftUI
import TestSupport
import Testing

@testable import DesignSystem

@MainActor
@Suite("Design system")
struct DesignSystemTests {
    @Test func catalogIsTranslatedIntoEveryAppLanguage() {
        #expect(LocalizationAudit.keyCount(in: Bundle.designSystem, language: "tr") > 0)
        #expect(LocalizationAudit.missingKeys(in: Bundle.designSystem).isEmpty)
    }

    @Test(arguments: [
        RepositoryError.offline, .notAuthenticated, .forbidden, .alreadyInHousehold, .rejected,
        .unexpected,
    ])
    func everyRepositoryErrorHasAMessage(_ error: RepositoryError) {
        let message = error.userMessage
        #expect(!message.isEmpty)
        #expect(!message.contains("error."), "a raw key means the translation is missing")
    }

    @Test(arguments: [AuthError.invalidOrExpiredCode, .rateLimited, .offline, .unexpected])
    func everyAuthErrorHasAMessage(_ error: AuthError) {
        let message = error.userMessage
        #expect(!message.isEmpty)
        #expect(!message.contains("error."))
    }

    @Test func tooLongMessageNamesTheLimit() {
        #expect(ValidationError.tooLong(maximum: 60).userMessage.contains("60"))
    }

    @Test func offlineAuthAndRepositoryMessagesMatch() {
        #expect(AuthError.offline.userMessage == RepositoryError.offline.userMessage)
    }

    @Test(arguments: [("tr", "Geri al"), ("en", "Undo")])
    func undoActionIsTranslatedPerLanguage(language: String, expected: String) throws {
        let path = try #require(Bundle.designSystem.path(forResource: language, ofType: "lproj"))
        let localized = try #require(Bundle(path: path))
        let value = localized.localizedString(forKey: "action.undo", value: nil, table: nil)
        #expect(value == expected)
    }

    @Test func semanticColoursResolveFromTheCatalog() {
        var light = EnvironmentValues()
        light.colorScheme = .light
        var dark = EnvironmentValues()
        dark.colorScheme = .dark
        // A colour missing from the catalog resolves to transparent black.
        #expect(Color.monduoAccent.resolve(in: light).opacity > 0)
        let adaptive: [Color] = [
            .monduoBackground, .monduoSurface, .monduoPrimaryText, .monduoSecondaryText,
            .monduoAccentText, .monduoOnAccent, .monduoIncome, .monduoExpense, .monduoWarning,
        ]
        for color in adaptive {
            #expect(color.resolve(in: light).opacity > 0)
            #expect(color.resolve(in: light).red != color.resolve(in: dark).red)
        }
    }

    /// A name missing from the catalog would show as transparent; a pale text could not be read.
    @Test(arguments: MonduoTheme.allCases, [ColorScheme.light, .dark])
    func everyThemeIsCompleteAndReadable(_ theme: MonduoTheme, _ scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        for name in [
            "Background", "Surface", "PrimaryText", "SecondaryText", "Accent", "AccentText",
            "OnAccent",
        ] {
            #expect(theme.color(name).resolve(in: environment).opacity == 1, "\(name)")
        }
        let texts = [
            theme.color("PrimaryText"), theme.color("SecondaryText"), theme.color("AccentText"),
            .monduoIncome, .monduoExpense, .monduoWarning,
        ]
        for text in texts {
            for background in ["Background", "Surface"] {
                #expect(contrast(text, theme.color(background), in: environment) >= 4.5)
            }
        }
        #expect(
            contrast(theme.color("OnAccent"), theme.color("AccentText"), in: environment) >= 4.5)
    }

    @Test func theChosenAppearanceIsKept() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let settings = AppearanceSettings(defaults: defaults)
        #expect(settings.theme == .monduo)
        #expect(settings.mode == .system)
        settings.theme = .plum
        settings.mode = .dark
        let reopened = AppearanceSettings(defaults: defaults)
        #expect(reopened.theme == .plum)
        #expect(reopened.mode == .dark)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func textColoursMeetTheMinimumContrast(_ scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let texts: [Color] = [
            .monduoPrimaryText, .monduoSecondaryText, .monduoAccentText, .monduoIncome,
            .monduoExpense, .monduoWarning,
        ]
        for text in texts {
            for background in [Color.monduoBackground, .monduoSurface] {
                #expect(
                    contrast(text, background, in: environment) >= 4.5, "\(text) on \(background)")
            }
        }
        #expect(contrast(.monduoOnAccent, .monduoAccentText, in: environment) >= 4.5)
    }

    #if canImport(AppKit)
        @Test(arguments: MonduoLogo.Lockup.allCases)
        func everyLogoLockupIsInTheCatalog(_ lockup: MonduoLogo.Lockup) {
            #expect(Bundle.designSystem.image(forResource: lockup.rawValue) != nil)
        }
    #endif

    /// WCAG 2.2 contrast ratio.
    private func contrast(_ a: Color, _ b: Color, in environment: EnvironmentValues) -> Float {
        func luminance(_ color: Color) -> Float {
            let c = color.resolve(in: environment)
            return 0.2126 * c.linearRed + 0.7152 * c.linearGreen + 0.0722 * c.linearBlue
        }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}
