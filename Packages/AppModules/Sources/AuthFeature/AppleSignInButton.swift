import AuthenticationServices
import DesignSystem
import SwiftUI

struct AppleSignInButton: View {
    let model: SignInModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        SignInWithAppleButton(.continue) { request in
            request.requestedScopes = [.email]
            request.nonce = model.beginAppleSignIn()
        } onCompletion: { result in
            switch result {
            case .success(let authorization):
                let credential = authorization.credential as? ASAuthorizationAppleIDCredential
                Task { await model.finishAppleSignIn(identityToken: credential?.identityToken) }
            case .failure(let error):
                // Closing the sheet is a choice, not an error.
                if (error as? ASAuthorizationError)?.code != .canceled { model.failAppleSignIn() }
            }
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        // The system button keeps the style it was created with.
        .id(colorScheme)
        .frame(height: 50)
        .clipShape(.capsule)
        .disabled(model.isBusy)
    }
}
