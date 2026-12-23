#if os(iOS)
    import DesignSystem
    import SwiftUI

    /// Turning reminders on asks for permission at that moment, not at launch.
    struct ReminderSection: View {
        @AppStorage(PaymentReminders.settingKey) private var isOn = false
        @State private var isDenied = false
        @Environment(\.openURL) private var openURL
        @Environment(\.scenePhase) private var scenePhase

        var body: some View {
            Section {
                Toggle("Ödeme günlerini hatırlat", isOn: $isOn)
                    .onChange(of: isOn) { _, wantsReminders in
                        // Also runs when a refusal switches it back off; the hint has to stay then.
                        guard wantsReminders else { return }
                        isDenied = false
                        Task {
                            guard await !PaymentReminders.requestPermission() else { return }
                            isOn = false
                            isDenied = true
                        }
                    }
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
