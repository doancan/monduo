#if os(iOS)
    import SwiftUI

    /// A row that reads side by side, and top to bottom when its pieces no longer fit next to each
    /// other. Up to the standard text size a long name wraps beside its amount; above it, the row
    /// stacks as soon as something would have to wrap, and always at the accessibility sizes.
    struct RowStack<Content: View>: View {
        @Environment(\.dynamicTypeSize) private var typeSize
        var alignment: VerticalAlignment = .center
        var spacing: CGFloat = 12
        @ViewBuilder let content: Content

        var body: some View {
            if typeSize.isAccessibilitySize {
                stacked
            } else if typeSize > .large {
                ViewThatFits(in: .horizontal) {
                    sideBySide
                    stacked
                }
            } else {
                sideBySide
            }
        }

        private var sideBySide: some View {
            HStack(alignment: alignment, spacing: spacing) { content }
        }

        private var stacked: some View {
            VStack(alignment: .leading, spacing: 4) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.isRowStacked, true)
        }
    }

    /// The last column of a `RowStack`: against the trailing edge beside the others, and lined up
    /// with them when stacked.
    struct RowColumn<Content: View>: View {
        @Environment(\.isRowStacked) private var isStacked
        @ViewBuilder let content: Content

        var body: some View {
            VStack(alignment: isStacked ? .leading : .trailing, spacing: 2) { content }
        }
    }

    /// Short choices side by side, or two to a line when they do not all fit.
    struct ChipRow<Item: Hashable, Chip: View>: View {
        let items: [Item]
        /// Spread over the whole row, or kept together at its start.
        var fillsWidth = true
        @ViewBuilder let chip: (Item) -> Chip

        var body: some View {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    ForEach(items, id: \.self) {
                        chip($0).fixedSize().frame(maxWidth: fillsWidth ? .infinity : nil)
                    }
                }
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2),
                    spacing: 8
                ) {
                    ForEach(items, id: \.self) { chip($0) }
                }
            }
        }
    }

    extension View {
        /// An amount is read as one number, so it is never broken or cut.
        func wholeAmount() -> some View {
            lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }
    }

    extension EnvironmentValues {
        @Entry fileprivate var isRowStacked = false
    }
#endif
