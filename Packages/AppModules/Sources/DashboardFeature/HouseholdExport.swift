import Core
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A copy of everything the member can see, as a readable JSON file they can keep anywhere.
struct HouseholdExport: Transferable {
    let data: Data

    static var fileName: String { "Monduo-\(CalendarDay(.now).text).json" }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.data }
    }
}
