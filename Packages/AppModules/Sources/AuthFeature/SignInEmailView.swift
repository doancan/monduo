import DesignSystem
import SwiftUI

/// Asks for the address the code is sent to.
struct SignInEmailView: View {
    @Bindable var model: SignInModel
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("signIn.email.intro", bundle: .module)
                    .foregroundStyle(Color.monduoSecondaryText)
                TextField(text: $model.email, prompt: Text("signIn.email.prompt", bundle: .module))
                {
                    Text("signIn.email.label", bundle: .module)
                }
                .textInput(.email)
                .focused($isFocused)
                .submitLabel(.send)
                .onSubmit(send)
                .signInField()
                if model.step == .email {
                    SignInErrorLabel(error: model.error)
                }
                Text("signIn.method.note", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(Color.monduoSecondaryText)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .monduoScreen()
        .navigationTitle(Text("signIn.email.title", bundle: .module))
        .safeAreaInset(edge: .bottom) {
            SignInSendButton(isSubmitting: model.isSubmitting, action: send)
        }
        .navigationDestination(
            isPresented: Binding(
                get: { if case .code = model.step { true } else { false } },
                set: { if !$0 { model.changeEmail() } })
        ) {
            SignInCodeView(model: model)
        }
        .onAppear { isFocused = true }
    }

    private func send() {
        Task { await model.requestCode() }
    }
}

private struct SignInSendButton: View {
    let isSubmitting: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isSubmitting {
                    ProgressView()
                }
                Text(
                    isSubmitting ? "signIn.email.submitting" : "signIn.email.submit",
                    bundle: .module)
            }
            .frame(maxWidth: .infinity)
            .prominentButtonLabel()
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .disabled(isSubmitting)
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
    }
}

extension View {
    /// The single, roomy input of a sign-in screen.
    func signInField() -> some View {
        padding(.horizontal, 18)
            .frame(minHeight: 56)
            .background(Color.monduoSurface, in: .rect(cornerRadius: 18))
    }
}
