import SwiftUI

extension View {
    /// Label colour for `.borderedProminent` and `.glassProminent` buttons. The accent is light in
    /// dark mode, where the system's white label would be unreadable.
    public func prominentButtonLabel() -> some View {
        modifier(ProminentButtonLabel())
    }
}

private struct ProminentButtonLabel: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.foregroundStyle(isEnabled ? Color.monduoOnAccent : Color.secondary)
    }
}
