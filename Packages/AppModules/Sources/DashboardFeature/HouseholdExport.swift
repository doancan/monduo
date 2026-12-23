import Core
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A copy of everything the member can see, as a readable JSON file they can keep in iCloud Drive or
/// anywhere else.
struct HouseholdExport: Transferable {
    let snapshot: HouseholdSnapshot

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try $0.data() }
            .suggestedFileName { _ in "Monduo-\(CalendarDay(.now).text).json" }
    }

    nonisolated func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(snapshot)
    }
}
