/// How a member is shown to the rest of the household: 1–40 characters after trimming.
public struct MemberName: Hashable, Sendable {
    public static let maximumLength = 40

    public let value: String

    public init(_ raw: String) throws(ValidationError) {
        value = try TrimmedText.validate(raw, maximum: Self.maximumLength)
    }
}
