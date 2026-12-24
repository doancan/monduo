import Foundation
import Testing

@testable import SupabaseBackend

/// What a household that has used the app for years runs into.
@Suite("Large household")
struct LargeHouseholdTests {
    /// The server caps every answer at its own `max_rows`, which the app cannot know.
    @Test(arguments: [100, 1000, 5000])
    func allRowsArriveWhateverTheServerCapsAnAnswerAt(cap: Int) async throws {
        let stored = Array(0..<2500)
        let rows = try await HouseholdWire.allRows { range in
            Array(stored.dropFirst(range.lowerBound).prefix(min(range.count, cap)))
        }
        #expect(rows == stored)
    }

    private struct DecodingThread: Decodable {
        let wasMain: Bool

        init(from decoder: any Decoder) throws { wasMain = Thread.isMainThread }
    }

    /// Years of records take tens of milliseconds to read, which the screen must not wait for.
    @MainActor
    @Test func anAnswerOfTheServerIsReadOffTheMainThread() async throws {
        let answer = try await HouseholdWire.decode(DecodingThread.self, from: Data("{}".utf8))
        #expect(!answer.wasMain)
    }
}
