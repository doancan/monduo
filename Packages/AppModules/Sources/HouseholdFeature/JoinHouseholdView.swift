import Core
import DesignSystem
import SwiftUI

/// Entering the code a family member shared.
struct JoinHouseholdView: View {
    @State var model: JoinHouseholdModel
    @FocusState private var isCodeFocused: Bool

    var body: some View {
        Form {
            Section {
                TextField(
                    text: $model.code, prompt: Text(verbatim: "ABCD EFGH")
                ) {
                    Text("household.join.codeLabel", bundle: .module)
                }
                .textInput(.inviteCode)
                .font(.system(.title2, design: .monospaced).weight(.semibold))
                .focused($isCodeFocused)
                .monduoRow()
            } header: {
                Text("household.join.codeLabel", bundle: .module)
            } footer: {
                if let message = errorMessage {
                    Label {
                        Text(message)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                    .foregroundStyle(Color.monduoExpense)
                } else {
                    Text("household.join.codeFooter", bundle: .module)
                }
            }
            MemberNameSection(name: $model.memberName)
        }
        .monduoScreen()
        .navigationTitle(Text("household.join.title", bundle: .module))
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await model.join() }
            } label: {
                HStack(spacing: 8) {
                    if model.isSubmitting { ProgressView() }
                    Text("household.join.submit", bundle: .module)
                }
                .frame(maxWidth: .infinity)
                .prominentButtonLabel()
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(!model.canSubmit)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .onAppear { isCodeFocused = true }
    }

    private var errorMessage: String? {
        switch model.error {
        case .codeNotAccepted: String(localized: "household.join.codeNotAccepted", bundle: .module)
        case .repository(let error): error.userMessage
        case nil: nil
        }
    }
}

/// How the other members will see this person.
struct MemberNameSection: View {
    @Binding var name: String

    var body: some View {
        Section {
            TextField(
                text: $name, prompt: Text("household.memberName.prompt", bundle: .module)
            ) {
                Text("household.memberName.label", bundle: .module)
            }
            .textInput(.givenName)
            .monduoRow()
        } header: {
            Text("household.memberName.label", bundle: .module)
        } footer: {
            Text("household.memberName.footer", bundle: .module)
        }
    }
}
