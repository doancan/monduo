/// Proof of identity from Sign in with Apple, to be exchanged for a session.
public struct AppleCredential: Equatable, Sendable {
    /// The JWT Apple signed for this sign-in.
    public let identityToken: String
    /// The unhashed value whose SHA-256 was sent to Apple; ties the token to this request.
    public let nonce: String

    public init(identityToken: String, nonce: String) {
        self.identityToken = identityToken
        self.nonce = nonce
    }
}
