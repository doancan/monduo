import Core
import Foundation

/// Backups as files in the app's own folder of the member's iCloud Drive, visible in the Files app.
/// They never pass through our server.
actor ICloudBackupStorage: BackupStorage {
    func files() async throws(BackupError) -> [BackupFile] {
        // Asks iCloud rather than the folder: a new phone does not know its files at first.
        _ = try folder()
        return try await ICloudFileQuery.run().sorted { $0.savedAt > $1.savedAt }
    }

    func save(_ data: Data, as name: String) async throws(BackupError) {
        let url = try folder().appending(path: name)
        try coordinate { coordinator, error, failed in
            coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &error) {
                do { try data.write(to: $0, options: .atomic) } catch { failed = true }
            }
        }
    }

    func read(_ file: BackupFile) async throws(BackupError) -> Data {
        let url = try folder().appending(path: file.name)
        try await download(url)
        var data: Data?
        try coordinate { coordinator, error, failed in
            coordinator.coordinate(readingItemAt: url, error: &error) {
                data = try? Data(contentsOf: $0)
                failed = data == nil
            }
        }
        guard let data else { throw .failed }
        return data
    }

    func delete(_ file: BackupFile) async throws(BackupError) {
        let url = try folder().appending(path: file.name)
        try coordinate { coordinator, error, failed in
            coordinator.coordinate(writingItemAt: url, options: .forDeleting, error: &error) {
                do { try FileManager.default.removeItem(at: $0) } catch { failed = true }
            }
        }
    }

    /// Waits here, not in the coordinated read: that would block without an end on a poor connection.
    private func download(_ url: URL) async throws(BackupError) {
        do { try FileManager.default.startDownloadingUbiquitousItem(at: url) } catch {
            throw .failed
        }
        for _ in 0..<120 {
            // A new URL each time, because a URL remembers the values it was asked for.
            let values = try? URL(filePath: url.path(percentEncoded: false))
                .resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
            if values?.ubiquitousItemDownloadingStatus == .current { return }
            do { try await Task.sleep(for: .milliseconds(500)) } catch { throw .failed }
        }
        throw .offline
    }

    private func folder() throws(BackupError) -> URL {
        guard let root = FileManager.default.url(forUbiquityContainerIdentifier: nil) else {
            throw .unavailable
        }
        let folder = root.appending(path: "Documents", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw .failed
        }
        return folder
    }

    private func coordinate(
        _ access: (NSFileCoordinator, inout NSError?, inout Bool) -> Void
    ) throws(BackupError) {
        var error: NSError?
        var failed = false
        access(NSFileCoordinator(), &error, &failed)
        if error != nil || failed { throw .failed }
    }
}

/// One question to iCloud: which backups are there?
@MainActor
private enum ICloudFileQuery {
    static func run() async throws(BackupError) -> [BackupFile] {
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE '*.json'", NSMetadataItemFSNameKey)
        let finished = NotificationCenter.default.notifications(
            named: .NSMetadataQueryDidFinishGathering)
        guard query.start() else { throw .failed }
        var isLate = false
        let timeout = Task {
            try await Task.sleep(for: .seconds(20))
            isLate = true
            NotificationCenter.default.post(name: .NSMetadataQueryDidFinishGathering, object: nil)
        }
        defer { timeout.cancel() }
        // Another query may finish first.
        for await _ in finished.map({ _ in () }) where isLate || !query.isGathering {
            break
        }
        query.stop()
        if isLate { throw .offline }
        return query.results.compactMap { result in
            guard let item = result as? NSMetadataItem,
                let name = item.value(forAttribute: NSMetadataItemFSNameKey) as? String,
                let date = item.value(forAttribute: NSMetadataItemFSContentChangeDateKey) as? Date
            else { return nil }
            return BackupFile(name: name, savedAt: date)
        }
    }
}
