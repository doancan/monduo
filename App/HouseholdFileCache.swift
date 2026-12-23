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

    init(directory: URL = .applicationSupportDirectory) {
        file = directory.appending(path: "household.json")
    }

    func load(for user: UserID) throws -> CachedHousehold? {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
        guard let stored = try? JSONDecoder().decode(Stored.self, from: data),
            stored.user == user.rawValue
        else { return nil }
        return stored.household
    }

    func save(_ household: CachedHousehold, for user: UserID) {
        do {
            let data = try JSONEncoder().encode(Stored(user: user.rawValue, household: household))
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var target = file
            try target.setResourceValues(values)
        } catch {
            // Without a cache the app still works; it only opens more slowly.
        }
    }

    func clear() {
        try? FileManager.default.removeItem(at: file)
    }
}
