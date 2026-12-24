#if os(iOS)
    import DesignSystem
    import SwiftUI

    /// Turning reminders on asks for permission at that moment, not at launch.
    struct ReminderSection: View {
        @AppStorage(PaymentReminders.settingKey) private var isOn = false
        @State private var isDenied = false
        @State private var isAsking = false
        @Environment(\.openURL) private var openURL
        @Environment(\.scenePhase) private var scenePhase

        /// On only once it is allowed: notifications planned before that are dropped by iOS.
        private var choice: Binding<Bool> {
            Binding(
                get: { isOn || isAsking },
                set: { wanted in
                    guard wanted else {
                        isOn = false
                        return
                    }
                    isAsking = true
                    Task {
                        isOn = await PaymentReminders.requestPermission()
                        isDenied = !isOn
                        isAsking = false
                    }
                })
        }

        var body: some View {
            Section {
                Toggle("Ödeme günlerini hatırlat", isOn: choice)
                    .disabled(isAsking)
                if isDenied {
                    Button("Bildirimlere Ayarlar'dan izin verin") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .monduoAction()
                }
            } header: {
                Text("Hatırlatmalar")
            } footer: {
                Text(
                    "Fatura, abonelik ve ekstreler bir gün, biten garantiler bir hafta önce hatırlatılır. Hatırlatmalar yalnızca bu telefonda kurulur."
                )
            }
            // Permission can be taken back in the system's settings at any time.
            .task(id: scenePhase) {
                guard scenePhase == .active, isOn else { return }
                isDenied = await PaymentReminders.isDenied()
            }
        }
    }
#endif
