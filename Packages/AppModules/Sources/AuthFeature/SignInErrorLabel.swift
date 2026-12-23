import DesignSystem
import SwiftUI

/// What went wrong, in the user's words; empty while there is no error.
struct SignInErrorLabel: View {
    let error: SignInModel.Failure?

    var body: some View {
        if let message {
            Label {
                Text(message)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
            }
            .font(.subheadline)
            .foregroundStyle(Color.monduoExpense)
        }
    }

    private var message: String? {
        switch error {
        case .invalidEmail(.invalidFormat):
            String(localized: "signIn.email.invalid", bundle: .module)
        case .invalidCode(.invalidFormat):
            String(localized: "signIn.code.invalid", bundle: .module)
        case .invalidEmail(let error), .invalidCode(let error): error.userMessage
        case .auth(let error): error.userMessage
        case nil: nil
        }
    }
}
