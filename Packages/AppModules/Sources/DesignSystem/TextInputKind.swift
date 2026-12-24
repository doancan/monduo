import SwiftUI

/// The kind of text a field collects. Sets the keyboard, autofill content type and capitalisation
/// together so every field of a kind behaves the same. The iOS-only modifiers are compiled out on
/// macOS, where the package is only built for tests.
public enum TextInputKind {
    /// Free text such as names of items or households.
    case sentence
    case email
    case oneTimeCode
    /// Letters and digits typed from another screen or read aloud.
    case inviteCode
    case givenName
}

extension View {
    public func textInput(_ kind: TextInputKind) -> some View {
        modifier(TextInputModifier(kind: kind))
    }
}

extension View {
    /// Selects an amount when its field is entered, so that typing replaces it: digits added to an
    /// old amount make another amount. Applied once at the root, for every decimal field.
    public func selectsAmountsOnEditing() -> some View {
        #if os(iOS)
            onReceive(
                NotificationCenter.default.publisher(
                    for: UITextField.textDidBeginEditingNotification)
            ) { notification in
                guard let field = notification.object as? UITextField,
                    field.keyboardType == .decimalPad
                else { return }
                // After the tap has placed the cursor.
                Task { field.selectAll(nil) }
                AmountEditing.shared.begin(field)
            }
        #else
            self
        #endif
    }
}

#if os(iOS)
    /// Selects an amount again once something else was tapped. A menu, a toggle or a date does not
    /// take the focus, so digits typed afterwards would be added to an amount that looks finished.
    /// The field keeps the focus: closing the keyboard moves the form, and the menu does not open.
    private final class AmountEditing: NSObject, UIGestureRecognizerDelegate {
        static let shared = AmountEditing()

        private weak var field: UITextField?
        private var wasLeft = false
        private lazy var tap: UITapGestureRecognizer = {
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
            tap.cancelsTouchesInView = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            return tap
        }()

        func begin(_ field: UITextField) {
            self.field = field
            wasLeft = false
            field.window?.addGestureRecognizer(tap)
        }

        @objc private func tapped() {
            guard let field, field.isFirstResponder else { return }
            let isInside = field.bounds.contains(tap.location(in: field))
            // Further taps in the field place the cursor.
            guard !isInside || wasLeft else { return }
            wasLeft = !isInside
            // After the tap has placed the cursor.
            Task { field.selectAll(nil) }
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { true }
    }
#endif

private struct TextInputModifier: ViewModifier {
    let kind: TextInputKind

    func body(content: Content) -> some View {
        #if os(iOS)
            switch kind {
            case .sentence:
                content
                    .textInputAutocapitalization(.sentences)
            case .email:
                content
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            case .oneTimeCode:
                content
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .autocorrectionDisabled()
            case .inviteCode:
                content
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
            case .givenName:
                content
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
            }
        #else
            content.autocorrectionDisabled(kind != .sentence)
        #endif
    }
}
