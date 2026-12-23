import Foundation

public struct Household: Hashable, Sendable, Identifiable {
    public let id: HouseholdID
    public let name: HouseholdName

    public init(id: HouseholdID, name: HouseholdName) {
        self.id = id
        self.name = name
    }
}

/// A code that lets one person join, shown once.
public struct HouseholdInvite: Hashable, Sendable {
    public let code: String
    public let expiresAt: Date

    public init(code: String, expiresAt: Date) {
        self.code = code
        self.expiresAt = expiresAt
    }

    /// Two groups of four, easier to read aloud.
    public var grouped: String {
        "\(code.prefix(4)) \(code.dropFirst(4))"
    }
}
