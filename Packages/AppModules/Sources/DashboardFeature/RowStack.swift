#if os(iOS)
    import SwiftUI

    /// A row that reads side by side, and top to bottom at the accessibility text sizes, where a
    /// name and an amount no longer fit next to each other.
    struct RowStack<Content: View>: View {
        @Environment(\.dynamicTypeSize) private var typeSize
        var spacing: CGFloat = 12
        @ViewBuilder let content: Content

        var body: some View {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: spacing) { content }
            }
        }
    }
#endif
