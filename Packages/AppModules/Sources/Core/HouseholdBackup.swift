import Foundation

/// The file a member keeps of their household: the backup in iCloud and the export are the same.
public struct HouseholdBackup: Codable, Equatable, Sendable {
    /// Raised when older app versions could no longer read the file correctly.
    public static let currentVersion = 1

    public let version: Int
    public let household: HouseholdSnapshot

    public init(_ household: HouseholdSnapshot) {
        version = Self.currentVersion
        self.household = household
    }

    public func encoded() throws(BackupError) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        do { return try encoder.encode(self) } catch { throw .failed }
    }

    public init(decoding data: Data) throws(BackupError) {
        struct Header: Decodable { let version: Int }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let header = try? decoder.decode(Header.self, from: data) else { throw .unreadable }
        guard header.version <= Self.currentVersion else { throw .newerVersion }
        do { self = try decoder.decode(Self.self, from: data) } catch { throw .unreadable }
    }
}

/// The name of a backup: one file per household and day. The household is part of the name so that
/// starting over on the same day does not replace the backup of the old home with an empty one.
public struct BackupName: Equatable, Sendable {
    private static let suffix = ".json"
    private static let prefix = "Monduo-"
    private let household: String

    public init(household: UUID) {
        self.household = "-" + household.uuidString.prefix(8).lowercased()
    }

    public func text(on day: CalendarDay) -> String {
        Self.prefix + day.text + household + Self.suffix
    }

    /// Whether the file is a backup of this household.
    public func matches(_ file: BackupFile) -> Bool {
        file.name.hasPrefix(Self.prefix) && file.name.hasSuffix(household + Self.suffix)
    }
}
