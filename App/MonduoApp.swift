import DashboardFeature
import DesignSystem
import SwiftUI

@main
struct MonduoApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var launch = AppLaunch.fromMainBundle()

    var body: some Scene {
        WindowGroup {
            LaunchedView(launch: launch)
                .monduoAppearance()
                .selectsAmountsOnEditing()
        }
    }
}

private struct LaunchedView: View {
    let launch: AppLaunch

    var body: some View {
        switch launch {
        case .ready(let root):
            RootView(root: root)
        #if DEBUG
            case .sample:
                // `-tab budget` opens a given tab.
                MainTabs.sample(tab: UserDefaults.standard.string(forKey: "tab"))
        #endif
        case .misconfigured(let problem):
            MisconfiguredView(problem: problem)
        }
    }
}

/// Composition root: validates configuration once and wires the live services.
enum AppLaunch {
    case ready(RootModel)
    #if DEBUG
        /// No backend is configured: development builds run on made-up data.
        case sample
    #endif
    case misconfigured(AppConfiguration.Invalid)

    static func fromMainBundle() -> AppLaunch {
        do {
            let configuration = try AppConfiguration(
                infoDictionary: Bundle.main.infoDictionary ?? [:])
            return .ready(RootModel(services: .live(configuration)))
        } catch {
            #if DEBUG
                if case .missing = error { return .sample }
            #endif
            return .misconfigured(error)
        }
    }
}
