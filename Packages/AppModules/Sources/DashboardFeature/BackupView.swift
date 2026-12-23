#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Copies of the household in the member's own iCloud: make one, put one back, remove one.
    struct BackupView: View {
        @Bindable var model: BackupModel

        var body: some View {
            List {
                Group {
                    Section {
                        Toggle("Her gün otomatik yedekle", isOn: $model.isAutomatic)
                            .onChange(of: model.isAutomatic) { _, isOn in
                                if isOn { Task { await model.backUpIfDue() } }
                            }
                        Button {
                            Task { await model.backUp() }
                        } label: {
                            HStack {
                                Label("Şimdi yedekle", systemImage: "icloud.and.arrow.up")
                                Spacer()
                                if model.running == .save { ProgressView() }
                            }
                        }
                        .monduoAction()
                        .disabled(model.running != nil)
                    } footer: {
                        Text(
                            "Yedek, gördüğünüz bütün kayıtları içerir ve yalnızca sizin iCloud'unuzda durur: Dosyalar uygulamasında Monduo klasörü. Günlük yedek, uygulamayı açtığınızda alınır; son 10 yedek saklanır."
                        )
                    }
                    BackupStatus(model: model)
                    BackupFiles(model: model)
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("iCloud yedeği")
            .navigationBarTitleDisplayMode(.inline)
            .task { await model.load() }
            .refreshable { await model.load() }
        }
    }

    /// What the last action did, or what was in its way.
    private struct BackupStatus: View {
        let model: BackupModel

        var body: some View {
            if let failure = model.failure {
                Section {
                    Label(failure.error.message, systemImage: "exclamationmark.icloud")
                        .foregroundStyle(Color.monduoExpense)
                    if failure.canRetry {
                        Button("Tekrar dene") { Task { await model.retry() } }
                            .monduoAction()
                    }
                } header: {
                    Text(failure.action.failureTitle)
                }
                .task(id: failure) { announce(failure.error.message) }
            } else if let outcome = model.outcome {
                Section {
                    Label(outcome.message, systemImage: outcome.symbol)
                        .foregroundStyle(outcome.color)
                }
                .task(id: outcome) { announce(outcome.message) }
            }
        }

        private func announce(_ message: String) {
            AccessibilityNotification.Announcement(message).post()
        }
    }

    private struct BackupFiles: View {
        let model: BackupModel
        @State private var restoring: BackupFile?
        @State private var deleting: BackupFile?

        var body: some View {
            Section("Yedekler") {
                if let error = model.listError {
                    // The same reason is already above when an action failed for it.
                    if model.failure?.error != error {
                        Label(error.message, systemImage: "exclamationmark.icloud")
                            .foregroundStyle(Color.monduoExpense)
                    }
                    Button("Listeyi yenile") { Task { await model.load() } }
                        .monduoAction()
                } else if let files = model.files {
                    if files.isEmpty {
                        Text("Henüz yedek yok")
                            .foregroundStyle(Color.monduoSecondaryText)
                    }
                    ForEach(files) { file in
                        BackupRow(
                            model: model, file: file,
                            restore: { restoring = file }, delete: { deleting = file })
                    }
                } else {
                    ProgressView("iCloud'a bakılıyor…")
                }
            }
            .confirmationDialog(
                "\(restoring?.dateText ?? "") yedeği geri yüklensin mi?",
                isPresented: $restoring.isPresent(), titleVisibility: .visible,
                presenting: restoring
            ) { file in
                Button("Geri yükle") { Task { await model.restore(file) } }
            } message: { _ in
                Text(
                    "Evinizde olmayan kayıtlar eklenir; ortak olanları evdeki herkes görür. Mevcut kayıtlar değişmez."
                )
            }
            .confirmationDialog(
                "\(deleting?.dateText ?? "") yedeği silinsin mi?",
                isPresented: $deleting.isPresent(), titleVisibility: .visible, presenting: deleting
            ) { file in
                Button("Yedeği sil", role: .destructive) { Task { await model.delete(file) } }
            } message: { _ in
                Text("Yedek iCloud'unuzdan silinir. Evdeki kayıtlar değişmez.")
            }
        }
    }

    private struct BackupRow: View {
        let model: BackupModel
        let file: BackupFile
        let restore: () -> Void
        let delete: () -> Void

        private var progress: String? {
            switch model.running {
            case .restore(file): String(localized: "Geri yükleniyor…")
            case .delete(file): String(localized: "Siliniyor…")
            default: nil
            }
        }

        var body: some View {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.dateText)
                    if let progress {
                        Text(progress)
                            .font(.footnote)
                            .foregroundStyle(Color.monduoSecondaryText)
                    } else if model.isFromAnotherHome(file) {
                        Text("Başka bir evden")
                            .font(.footnote)
                            .foregroundStyle(Color.monduoSecondaryText)
                    }
                }
                Spacer()
                if progress != nil {
                    ProgressView()
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityHidden(true)
                } else {
                    Menu {
                        Button("Geri yükle", systemImage: "arrow.counterclockwise", action: restore)
                        Button(
                            "Yedeği sil", systemImage: "trash", role: .destructive, action: delete)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .monduoAction()
                    .disabled(model.running != nil)
                    .accessibilityLabel("\(file.dateText) yedeği için işlemler")
                }
            }
        }
    }

    extension BackupFile {
        fileprivate var dateText: String { savedAt.formatted(date: .long, time: .shortened) }
    }

    extension BackupModel.Action {
        fileprivate var failureTitle: String {
            switch self {
            case .save: String(localized: "Son yedek alınamadı")
            case .restore: String(localized: "Yedek geri yüklenemedi")
            case .delete: String(localized: "Yedek silinemedi")
            }
        }
    }

    extension Binding {
        /// True while there is a value; setting it to false removes the value.
        fileprivate func isPresent<Wrapped: Sendable>() -> Binding<Bool>
        where Value == Wrapped? {
            Binding<Bool>(
                get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil } })
        }
    }

    extension BackupModel.Outcome {
        fileprivate var message: String {
            switch self {
            case .saved: String(localized: "Yedek iCloud'a kaydedildi.")
            case .deleted: String(localized: "Yedek silindi.")
            case .restored(0): String(localized: "Yedekteki her şey zaten evinizde.")
            case .restored(let count): String(localized: "\(count) kayıt geri yüklendi.")
            case .waiting(let count):
                String(localized: "\(count) kayıt sırada. İnternete bağlanınca eklenecek.")
            }
        }

        private var isWaiting: Bool { if case .waiting = self { true } else { false } }
        fileprivate var symbol: String { isWaiting ? "clock" : "checkmark.circle" }
        fileprivate var color: Color { isWaiting ? .monduoWarning : .monduoIncome }
    }

    extension BackupError {
        fileprivate var message: String {
            switch self {
            case .unavailable:
                String(
                    localized:
                        "iCloud Drive kapalı. iPhone Ayarları'nda adınıza dokunun, iCloud Drive'ı ve Monduo'yu açın."
                )
            case .newerVersion:
                String(
                    localized:
                        "Bu yedek Monduo'nun daha yeni bir sürümüyle alınmış. Uygulamayı güncelleyip tekrar deneyin."
                )
            case .unreadable:
                String(localized: "Bu dosya okunamıyor. Başka bir yedek seçin.")
            case .offline:
                String(
                    localized: "Sunucuya ulaşılamıyor. İnternete bağlanınca tekrar deneyin.")
            case .failed:
                String(localized: "İşlem tamamlanamadı. Biraz sonra tekrar deneyin.")
            }
        }
    }
#endif
