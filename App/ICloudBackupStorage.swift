import Core
import Foundation

/// Backups as files in the app's own folder of the member's iCloud Drive, visible in the Files app.
/// They never pass through our server.
actor ICloudBackupStorage: BackupStorage {
    func files() async throws(BackupError) -> [BackupFile] {
        // Asks iCloud rather than the folder: a new phone does not know its files at first.
        _ = try folder()
        return await ICloudFileQuery.run().sorted { $0.savedAt > $1.savedAt }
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
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        var data: Data?
        // Waits until the file has been downloaded.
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
    static func run() async -> [BackupFile] {
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE '*.json'", NSMetadataItemFSNameKey)
        let finished = NotificationCenter.default.notifications(
            named: .NSMetadataQueryDidFinishGathering)
        guard query.start() else { return [] }
        // Another query may finish first.
        for await _ in finished.map({ _ in () }) where !query.isGathering { break }
        query.stop()
        return query.results.compactMap { result in
            guard let item = result as? NSMetadataItem,
                let name = item.value(forAttribute: NSMetadataItemFSNameKey) as? String,
                let date = item.value(forAttribute: NSMetadataItemFSContentChangeDateKey) as? Date
            else { return nil }
            return BackupFile(name: name, savedAt: date)
        }
    }
}
