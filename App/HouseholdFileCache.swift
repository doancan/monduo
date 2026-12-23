import Core
import Foundation

/// The last known household on this device, so that the app opens at once and keeps unsent changes.
/// The file is encrypted while the phone is locked, stays out of backups, and is removed on
/// sign-out.
actor HouseholdFileCache: HouseholdCache {
    private struct Stored: Codable {
        let user: UUID
        let household: CachedHousehold
    }

    private let file: URL
    private let unreadable: URL

    init(directory: URL = .applicationSupportDirectory) {
        file = directory.appending(path: "household.json")
        unreadable = directory.appending(path: "household-unreadable.json")
    }

    func load(for user: UserID) throws -> CachedHousehold? {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
        guard let stored = try? JSONDecoder().decode(Stored.self, from: data) else {
            // Damaged, or written by a newer version. It may hold unsent changes, so it is kept
            // where the next save does not reach it.
            try? FileManager.default.removeItem(at: unreadable)
            try FileManager.default.moveItem(at: file, to: unreadable)
            return nil
        }
        return stored.user == user.rawValue ? stored.household : nil
    }

    func save(_ household: CachedHousehold, for user: UserID) throws {
        let data = try JSONEncoder().encode(Stored(user: user.rawValue, household: household))
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        try excludeFromBackups(file)
    }

    private func excludeFromBackups(_ file: URL) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var target = file
        try target.setResourceValues(values)
    }

    func clear() {
        try? FileManager.default.removeItem(at: file)
        try? FileManager.default.removeItem(at: unreadable)
    }
}
