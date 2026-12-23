import Core
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A copy of everything the member can see, as a readable JSON file they can keep in iCloud Drive or
/// anywhere else.
struct HouseholdExport: Transferable {
    let load: @Sendable () async throws -> HouseholdSnapshot

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try Self.data(of: await $0.load()) }
            .suggestedFileName { _ in "Monduo-\(CalendarDay(.now).text).json" }
    }

    nonisolated static func data(of snapshot: HouseholdSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(snapshot)
    }
}
