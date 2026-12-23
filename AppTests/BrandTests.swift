import DesignSystem
import SwiftUI
import Testing

@testable import Monduo

@MainActor
@Suite("Brand")
struct BrandTests {
    /// `AccentColor` has to live in the app's catalog, so its values are a copy that could drift.
    @Test(arguments: [ColorScheme.light, .dark])
    func theAppAccentMatchesTheDesignSystem(_ scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let accent = Color("AccentColor", bundle: .main).resolve(in: environment)
        #expect(accent == Color.monduoAccentText.resolve(in: environment))
    }
}
