import SwiftUI

/// The Monduo logo as a vector that adapts to light and dark. Set its size with `frame(height:)`.
public struct MonduoLogo: View {
    public enum Lockup: String, CaseIterable, Sendable {
        case horizontal = "LogoHorizontal"
        case stacked = "LogoStacked"
        case symbol = "LogoSymbol"
    }

    private let lockup: Lockup

    public init(_ lockup: Lockup) {
        self.lockup = lockup
    }

    public var body: some View {
        Image(lockup.rawValue, bundle: .module)
            .resizable()
            .scaledToFit()
            .accessibilityLabel(Text(verbatim: "Monduo"))
    }
}
