import CryptoKit
import Foundation

extension UUID {
    /// The same identifier on every phone for the same event, so that two members who record it at
    /// the same time write one record instead of two.
    public init(sharedBy event: String) {
        var bytes = Array(SHA256.hash(data: Data(event.utf8)).prefix(16))
        // Marked as a custom identifier (RFC 9562, version 8).
        bytes[6] = bytes[6] & 0x0F | 0x80
        bytes[8] = bytes[8] & 0x3F | 0x80
        self = bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }

    /// For an event that is about several records, whatever their order.
    public init(sharedBy event: String, of records: some Sequence<UUID>) {
        self.init(sharedBy: ([event] + records.map(\.uuidString).sorted()).joined(separator: " "))
    }
}
