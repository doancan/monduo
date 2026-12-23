import Core
import DesignSystem
import SwiftUI

/// Passwordless sign-in. The first screen only offers the ways in; email continues on its own
/// screens. Belongs in a `NavigationStack`.
public struct SignInView: View {
    let model: SignInModel

    public init(model: SignInModel) {
        self.model = model
    }

    public var body: some View {
        // Everything stays on one page until large text needs scrolling.
        ViewThatFits(in: .vertical) {
            SignInWelcome(model: model)
            ScrollView { SignInWelcome(model: model) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .monduoScreen()
        .navigationDestination(
            isPresented: Binding(
                get: { model.step != .welcome },
                set: { if !$0 { model.leaveEmail() } })
        ) {
            SignInEmailView(model: model)
        }
    }
}

private struct SignInWelcome: View {
    let model: SignInModel

    var body: some View {
        VStack(spacing: 32) {
            Spacer(minLength: 24)
            SignInBrand()
            Spacer(minLength: 24)
            SignInOptions(model: model)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }
}

private struct SignInBrand: View {
    var body: some View {
        VStack(spacing: 28) {
            MonduoLogo(.stacked)
                .frame(height: 132)
            VStack(spacing: 10) {
                Text("signIn.welcome.title", bundle: .module)
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("signIn.welcome.subtitle", bundle: .module)
                    .foregroundStyle(Color.monduoSecondaryText)
            }
            .multilineTextAlignment(.center)
        }
    }
}

private struct SignInOptions: View {
    let model: SignInModel

    var body: some View {
        VStack(spacing: 12) {
            if model.isSigningInWithApple {
                ProgressView {
                    Text("signIn.code.submitting", bundle: .module)
                }
                .padding(.bottom, 8)
            } else if model.step == .welcome {
                SignInErrorLabel(error: model.error)
                    .padding(.bottom, 8)
            }
            AppleSignInButton(model: model)
            if model.offersEmail {
                Button {
                    model.chooseEmail()
                } label: {
                    Label {
                        Text("signIn.welcome.email", bundle: .module)
                    } icon: {
                        Image(systemName: "envelope.fill")
                    }
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .disabled(model.isBusy)
            }
            Link(destination: MonduoLinks.privacyPolicy) {
                Text("signIn.welcome.privacy", bundle: .module)
                    .font(.footnote)
                    .frame(minHeight: 44)
            }
            .tint(Color.monduoSecondaryText)
        }
    }
}
