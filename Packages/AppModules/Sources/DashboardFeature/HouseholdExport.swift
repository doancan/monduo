import Core
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A copy of everything the member can see, as a readable JSON file they can keep in iCloud Drive or
/// anywhere else.
struct HouseholdExport: Transferable {
    let load: @Sendable () async throws -> HouseholdSnapshot

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) {
            try HouseholdBackup(await $0.load()).encoded()
        }
        .suggestedFileName { _ in "Monduo-\(CalendarDay(.now).text).json" }
    }
}
