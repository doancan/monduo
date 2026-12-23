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
                                if model.activity == .saving { ProgressView() }
                            }
                        }
                        .monduoAction()
                        .disabled(model.activity != nil)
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

    /// What the last action did, or what is in its way.
    private struct BackupStatus: View {
        let model: BackupModel

        var body: some View {
            if let error = model.error {
                Section {
                    Label(error.message, systemImage: "exclamationmark.icloud")
                        .foregroundStyle(Color.monduoExpense)
                    Button("Tekrar dene") { Task { await model.load() } }
                        .monduoAction()
                }
                .onAppear { AccessibilityNotification.Announcement(error.message).post() }
            } else if let outcome = model.outcome {
                Section {
                    Label(outcome.message, systemImage: "checkmark.circle")
                        .foregroundStyle(Color.monduoIncome)
                }
                .onAppear { AccessibilityNotification.Announcement(outcome.message).post() }
            }
        }
    }

    private struct BackupFiles: View {
        let model: BackupModel
        @State private var restoring: BackupFile?
        @State private var deleting: BackupFile?

        var body: some View {
            Section("Yedekler") {
                if let files = model.files {
                    if files.isEmpty {
                        Text("Henüz yedek yok")
                            .foregroundStyle(Color.monduoSecondaryText)
                    }
                    ForEach(files) { file in
                        BackupRow(
                            file: file, isBusy: model.activity != nil,
                            restore: { restoring = file }, delete: { deleting = file })
                    }
                } else if model.error == nil {
                    ProgressView("iCloud'a bakılıyor…")
                }
                if model.activity == .restoring { ProgressView("Geri yükleniyor…") }
            }
            .confirmationDialog(
                "Bu yedek geri yüklensin mi?", isPresented: $restoring.isPresent(),
                titleVisibility: .visible, presenting: restoring
            ) { file in
                Button("Geri yükle") { Task { await model.restore(file) } }
            } message: { _ in
                Text(
                    "Evde olmayan kayıtlar eklenir ve evdeki herkes görür. Mevcut kayıtlar değişmez."
                )
            }
            .confirmationDialog(
                "Bu yedek silinsin mi?", isPresented: $deleting.isPresent(),
                titleVisibility: .visible, presenting: deleting
            ) { file in
                Button("Yedeği sil", role: .destructive) { Task { await model.delete(file) } }
            } message: { _ in
                Text("Yedek iCloud'unuzdan silinir. Evdeki kayıtlar değişmez.")
            }
        }
    }

    private struct BackupRow: View {
        let file: BackupFile
        let isBusy: Bool
        let restore: () -> Void
        let delete: () -> Void

        var body: some View {
            HStack {
                Text(file.savedAt.formatted(date: .long, time: .shortened))
                Spacer()
                Menu {
                    Button("Geri yükle", systemImage: "arrow.counterclockwise", action: restore)
                    Button("Yedeği sil", systemImage: "trash", role: .destructive, action: delete)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .monduoAction()
                .disabled(isBusy)
                .accessibilityLabel("Yedek işlemleri")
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
            case .restored(0): String(localized: "Yedekteki her şey zaten evinizde.")
            case .restored(let count): String(localized: "\(count) kayıt geri yüklendi.")
            }
        }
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
