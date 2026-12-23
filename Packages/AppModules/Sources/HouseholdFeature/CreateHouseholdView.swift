import Core
import DesignSystem
import SwiftUI

/// First-run step: name the household.
public struct CreateHouseholdView: View {
    @Bindable var model: CreateHouseholdModel
    @FocusState private var isNameFocused: Bool

    public init(model: CreateHouseholdModel) {
        self.model = model
    }

    public var body: some View {
        Form {
            Section {
                Text("household.create.intro", bundle: .module)
                    .foregroundStyle(Color.monduoSecondaryText)
                    .listRowBackground(Color.clear)
            }

            Section {
                TextField(
                    text: $model.name,
                    prompt: Text("household.create.namePrompt", bundle: .module)
                ) {
                    Text("household.create.nameLabel", bundle: .module)
                }
                .textInput(.sentence)
                .focused($isNameFocused)
                .submitLabel(.done)
                .onSubmit(submit)
                .monduoRow()
            } header: {
                Text("household.create.nameLabel", bundle: .module)
            } footer: {
                if let message = errorMessage {
                    Label {
                        Text(message)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                    .foregroundStyle(Color.monduoExpense)
                } else {
                    Text(
                        "household.create.nameFooter \(HouseholdName.maximumLength)",
                        bundle: .module)
                }
            }

            MemberNameSection(name: $model.memberName)

            Section {
                NavigationLink {
                    JoinHouseholdView(model: model.makeJoinModel())
                } label: {
                    Label {
                        Text("household.join.link", bundle: .module)
                    } icon: {
                        Image(systemName: "envelope.open")
                    }
                }
                .monduoRow()
            } footer: {
                Text("household.join.linkFooter", bundle: .module)
            }
        }
        .monduoScreen()
        .navigationTitle(Text("household.create.title", bundle: .module))
        .safeAreaInset(edge: .bottom) {
            Button(action: submit) {
                HStack(spacing: 8) {
                    if model.isSubmitting {
                        ProgressView()
                    }
                    Text(
                        model.isSubmitting
                            ? "household.create.submitting" : "household.create.submit",
                        bundle: .module)
                }
                .frame(maxWidth: .infinity)
                .prominentButtonLabel()
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(model.isSubmitting)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .onAppear { isNameFocused = true }
    }

    private var errorMessage: String? {
        switch model.error {
        case .invalidName(let error): error.userMessage
        case .repository(let error): error.userMessage
        case nil: nil
        }
    }

    private func submit() {
        Task { await model.create() }
    }
}
