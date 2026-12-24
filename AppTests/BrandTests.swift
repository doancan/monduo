import DesignSystem
import SwiftUI
import Testing

@testable import Monduo

@MainActor
@Suite("Brand")
struct BrandTests {
    /// The app's catalog matches the brand's own theme, whatever was last chosen on this simulator.
    init() { AppearanceSettings.shared.theme = .monduo }

    /// `AccentColor` has to live in the app's catalog, so its values are a copy that could drift.
    @Test(arguments: [ColorScheme.light, .dark])
    func theAppAccentMatchesTheDesignSystem(_ scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let accent = Color("AccentColor", bundle: .main).resolve(in: environment)
        #expect(accent == Color.monduoAccentText.resolve(in: environment))
    }

    /// The launch screen reads its colour from the app's catalog; a drift would flash at start.
    @Test(arguments: [ColorScheme.light, .dark])
    func theLaunchScreenMatchesTheFirstScreen(_ scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let launch = Color("LaunchBackground", bundle: .main).resolve(in: environment)
        #expect(launch == Color.monduoBackground.resolve(in: environment))
    }

    /// SwiftUI also asks for colours while it draws away from the main thread.
    @Test func aCategoryColourCanBeReadOffTheMainThread() async {
        let colour = UIColor(Color.red.legibleInDarkMode)
        let brightness = await Task.detached {
            let dark = colour.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            var white: CGFloat = 0
            dark.getWhite(&white, alpha: nil)
            return white
        }.value
        #expect(brightness > 0)
    }
}
