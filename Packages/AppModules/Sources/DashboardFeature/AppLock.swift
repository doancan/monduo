#if os(iOS)
    import DesignSystem
    import LocalAuthentication
    import SwiftUI

    /// Asks for Face ID, Touch ID or the passcode when the app is opened, if the member wants that.
    @Observable
    final class AppLock {
        static let settingKey = "settings.appLock"
        /// A short look at another app does not lock.
        static let grace: TimeInterval = 60

        private(set) var isLocked: Bool
        /// Hides the content in the app switcher.
        private(set) var isCovered = false
        private(set) var isAsking = false
        /// Closing the prompt makes the app active again, so asking by itself has to stop there.
        @ObservationIgnored private var asksByItself = true
        @ObservationIgnored private var leftAt: Date?
        @ObservationIgnored private let defaults: UserDefaults
        @ObservationIgnored private let now: () -> Date
        @ObservationIgnored private let authenticate: () async -> Bool

        init(
            defaults: UserDefaults = .standard, now: @escaping () -> Date = { .now },
            authenticate: @escaping () async -> Bool = AppLock.askOwner
        ) {
            self.defaults = defaults
            self.now = now
            self.authenticate = authenticate
            isLocked = defaults.bool(forKey: Self.settingKey)
        }

        private var isOn: Bool { defaults.bool(forKey: Self.settingKey) }

        func phaseChanged(to phase: ScenePhase) {
            switch phase {
            case .active:
                if isOn, let leftAt, now().timeIntervalSince(leftAt) >= Self.grace {
                    isLocked = true
                }
                leftAt = nil
                isCovered = false
            case .background:
                leftAt = leftAt ?? now()
                asksByItself = true
                isCovered = isOn
            default:
                // Also while Face ID itself is on the screen.
                isCovered = isOn
            }
        }

        func unlock() async {
            guard isLocked, !isAsking else { return }
            isAsking = true
            defer { isAsking = false }
            if await authenticate() { isLocked = false }
        }

        /// Asks once each time the app is opened; after a refusal the button does.
        func unlockOnOpening() async {
            guard isLocked, asksByItself else { return }
            asksByItself = false
            await unlock()
        }

        /// Whether the phone has a passcode at all; without one there is nothing to ask for.
        static var isAvailable: Bool {
            LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        }

        static func askOwner() async -> Bool {
            let reason = String(localized: "Evinizin kayıtlarını açmak için")
            return
                (try? await LAContext().evaluatePolicy(
                    .deviceOwnerAuthentication, localizedReason: reason)) ?? false
        }
    }

    extension View {
        /// Locks everything in this window, sheets included, when the member turned that on.
        public func locksWithFaceID() -> some View { modifier(AppLockModifier()) }
    }

    private struct AppLockModifier: ViewModifier {
        @State private var lock = AppLock()
        @State private var window: UIWindow?
        @Environment(\.scenePhase) private var scenePhase

        func body(content: Content) -> some View {
            content
                .onChange(of: scenePhase, initial: true) { _, phase in
                    lock.phaseChanged(to: phase)
                }
                .onChange(of: lock.isLocked || lock.isCovered, initial: true) { _, isHidden in
                    isHidden ? cover() : uncover()
                }
                .task(id: scenePhase) {
                    if scenePhase == .active { await lock.unlockOnOpening() }
                }
                .onDisappear { uncover() }
        }

        /// A window of its own: an overlay would stay below open sheets.
        private func cover() {
            guard window == nil,
                let scene = UIApplication.shared.connectedScenes
                    .compactMap({ $0 as? UIWindowScene }).first
            else { return }
            let cover = UIWindow(windowScene: scene)
            cover.windowLevel = .alert + 1
            // VoiceOver must not read the amounts below the lock.
            cover.accessibilityViewIsModal = true
            cover.rootViewController = UIHostingController(
                rootView: LockScreen(lock: lock).monduoAppearance())
            cover.isHidden = false
            window = cover
        }

        private func uncover() {
            window?.isHidden = true
            window = nil
        }
    }

    private struct LockScreen: View {
        let lock: AppLock

        var body: some View {
            VStack(spacing: 24) {
                MonduoLogo(.symbol)
                    .frame(height: 72)
                    .accessibilityHidden(true)
                if lock.isLocked {
                    Text("Monduo kilitli")
                        .font(.title3.weight(.semibold))
                    Button {
                        Task { await lock.unlock() }
                    } label: {
                        Text("Kilidi aç").prominentButtonLabel()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(lock.isAsking)
                }
            }
            .monduoScreen()
        }
    }

    /// The switch in the settings. Turning it on asks once, so nobody locks themselves out.
    struct AppLockSection: View {
        @AppStorage(AppLock.settingKey) private var isOn = false
        @State private var isAsking = false

        private var choice: Binding<Bool> {
            Binding(
                get: { isOn },
                set: { wanted in
                    isAsking = true
                    Task {
                        if await AppLock.askOwner() { isOn = wanted }
                        isAsking = false
                    }
                })
        }

        var body: some View {
            Section {
                Toggle(isOn: choice) {
                    Label("Face ID ile kilitle", systemImage: "faceid")
                }
                .disabled(isAsking || !(AppLock.isAvailable || isOn))
            } footer: {
                if AppLock.isAvailable {
                    Text(
                        "Monduo'yu açarken ya da bir dakikadan uzun ayrılıp dönünce Face ID veya iPhone'un parolası istenir."
                    )
                } else {
                    Text("Önce iPhone Ayarları'nda bir parola belirleyin.")
                }
            }
        }
    }
#endif
