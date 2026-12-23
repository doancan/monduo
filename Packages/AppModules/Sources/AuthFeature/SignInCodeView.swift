import Core
import DesignSystem
import SwiftUI

/// Asks for the emailed code. The last digit submits it, so there is no button to press.
struct SignInCodeView: View {
    @Bindable var model: SignInModel
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if case .code(let address) = model.step {
                    Text("signIn.code.sentTo \(address.value)", bundle: .module)
                        .foregroundStyle(Color.monduoSecondaryText)
                }
                TextField(text: $model.code, prompt: Text(verbatim: "000000")) {
                    Text("signIn.code.label", bundle: .module)
                }
                .textInput(.oneTimeCode)
                .font(.largeTitle.monospacedDigit().weight(.semibold))
                .multilineTextAlignment(.center)
                .focused($isFocused)
                .onChange(of: model.code) {
                    if model.isCodeComplete { Task { await model.verifyCode() } }
                }
                .signInField()
                if model.isSubmitting {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("signIn.code.submitting", bundle: .module)
                    }
                    .foregroundStyle(Color.monduoSecondaryText)
                } else {
                    SignInErrorLabel(error: model.error)
                }
                SignInResendButton(model: model)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .monduoScreen()
        .navigationTitle(Text("signIn.code.title", bundle: .module))
        .sensoryFeedback(.error, trigger: model.error) { _, error in error != nil }
        .onAppear { isFocused = true }
    }
}

private struct SignInResendButton: View {
    let model: SignInModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let seconds = model.secondsUntilResend()
            if seconds > 0 {
                // Plain text, not a disabled button: people need to read the countdown.
                Text("signIn.code.resendIn \(seconds)", bundle: .module)
                    .monospacedDigit()
                    .foregroundStyle(Color.monduoSecondaryText)
                    .frame(minHeight: 44)
            } else {
                Button {
                    Task { await model.resendCode() }
                } label: {
                    Text("signIn.code.resend", bundle: .module)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .monduoAction()
                .disabled(model.isBusy)
            }
        }
    }
}
