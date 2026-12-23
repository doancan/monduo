import Core
import CryptoKit
import Foundation
import Observation

/// Passwordless sign-in: with Apple and, where offered, with a code sent to an email address.
@Observable
public final class SignInModel {
    public enum Step: Equatable {
        /// Choosing how to sign in.
        case welcome
        case email
        case code(EmailAddress)
    }

    public enum Failure: Equatable {
        case invalidEmail(ValidationError)
        case invalidCode(ValidationError)
        case auth(AuthError)
    }

    /// Mirrors the server's per-address resend limit (`auth.email.max_frequency`).
    public static let resendInterval: TimeInterval = 60

    public private(set) var step = Step.welcome
    public var email = "" {
        didSet { if email != oldValue { error = nil } }
    }
    public var code = "" {
        didSet { if code != oldValue { error = nil } }
    }
    public private(set) var isSubmitting = false
    public private(set) var isSigningInWithApple = false
    public private(set) var error: Failure?

    public var isBusy: Bool { isSubmitting || isSigningInWithApple }

    public var isCodeComplete: Bool { (try? OneTimeCode(code)) != nil }

    /// Whether an emailed code is offered next to Apple.
    public let offersEmail: Bool

    private let auth: any AuthService
    private let now: () -> Date
    private let onSignedIn: (UserID) -> Void
    private var codeSentAt: Date?
    private var appleNonce: String?

    /// - Parameters:
    ///   - offersEmail: Whether a code by email is offered next to Apple.
    ///   - now: The current time; injected so the resend countdown is testable.
    ///   - onSignedIn: Called once after a successful verification.
    public init(
        auth: any AuthService, offersEmail: Bool, now: @escaping () -> Date = Date.init,
        onSignedIn: @escaping (UserID) -> Void
    ) {
        self.auth = auth
        self.offersEmail = offersEmail
        self.now = now
        self.onSignedIn = onSignedIn
    }

    public func requestCode() async {
        guard !isBusy else { return }
        let address: EmailAddress
        do {
            address = try EmailAddress(email)
        } catch {
            self.error = .invalidEmail(error)
            return
        }
        await send(to: address)
    }

    public func resendCode() async {
        guard case .code(let address) = step, secondsUntilResend() == 0, !isBusy else {
            return
        }
        await send(to: address)
    }

    public func verifyCode() async {
        guard case .code(let address) = step, !isBusy else { return }
        let oneTimeCode: OneTimeCode
        do {
            oneTimeCode = try OneTimeCode(code)
        } catch {
            self.error = .invalidCode(error)
            return
        }

        isSubmitting = true
        defer { isSubmitting = false }
        do {
            onSignedIn(try await auth.signIn(email: address, code: oneTimeCode))
        } catch {
            code = ""
            self.error = .auth(error)
        }
    }

    /// Starts a Sign in with Apple request and returns the hashed nonce to send with it.
    public func beginAppleSignIn() -> String {
        error = nil
        let nonce = SymmetricKey(size: .bits256).withUnsafeBytes { Self.hex($0) }
        appleNonce = nonce
        return Self.hex(SHA256.hash(data: Data(nonce.utf8)))
    }

    /// Exchanges Apple's identity token for a session. Each nonce is used at most once.
    public func finishAppleSignIn(identityToken: Data?) async {
        guard !isBusy else { return }
        guard let nonce = appleNonce, let identityToken,
            let token = String(data: identityToken, encoding: .utf8)
        else {
            failAppleSignIn()
            return
        }
        appleNonce = nil

        isSigningInWithApple = true
        defer { isSigningInWithApple = false }
        do {
            onSignedIn(
                try await auth.signIn(with: AppleCredential(identityToken: token, nonce: nonce)))
        } catch {
            self.error = .auth(error)
        }
    }

    /// Apple's sheet ended without a usable credential, other than by the user closing it.
    public func failAppleSignIn() {
        appleNonce = nil
        error = .auth(.unexpected)
    }

    private static func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    public func chooseEmail() {
        guard offersEmail else { return }
        error = nil
        step = .email
    }

    /// Back to the first screen; the typed address is kept.
    public func leaveEmail() {
        error = nil
        step = .welcome
    }

    public func changeEmail() {
        step = .email
        code = ""
        error = nil
    }

    /// Whole seconds left before another code may be requested; 0 when allowed.
    public func secondsUntilResend() -> Int {
        guard let codeSentAt else { return 0 }
        let remaining = Self.resendInterval - now().timeIntervalSince(codeSentAt)
        return max(0, Int(remaining.rounded(.up)))
    }

    private func send(to address: EmailAddress) async {
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await auth.requestCode(for: address)
            codeSentAt = now()
            code = ""
            error = nil
            step = .code(address)
        } catch {
            self.error = .auth(error)
        }
    }
}
