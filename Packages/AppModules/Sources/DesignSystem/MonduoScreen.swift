import SwiftUI

extension View {
    /// Brand background and text colour for a whole screen. Grouped rows still need `monduoRow()`,
    /// supporting text needs `Color.monduoSecondaryText`, and plain
    /// buttons need `monduoAction()`, because the text colour set here also reaches them.
    public func monduoScreen() -> some View {
        scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.monduoBackground, ignoresSafeAreaEdges: .all)
            .foregroundStyle(Color.monduoPrimaryText)
    }

    /// Colour of a plain text button: the accent, or the warning red when it deletes something.
    public func monduoAction(role: ButtonRole? = nil) -> some View {
        foregroundStyle(role == .destructive ? Color.monduoExpense : Color.monduoAccentText)
    }

    /// Card colour of a grouped row on `monduoBackground`.
    public func monduoRow() -> some View {
        listRowBackground(Color.monduoSurface)
    }
}
