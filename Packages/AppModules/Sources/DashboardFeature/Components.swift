#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// A day from 1 to 31 in two taps; a stepper would need up to thirty.
    struct DayOfMonthPicker: View {
        @Binding var day: Int

        var body: some View {
            Picker("Ayın günü", selection: $day) {
                ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
            }
        }
    }

    /// The one prominent action of every tab: always the trailing-most item in the navigation bar,
    /// so it never covers content.
    struct QuickAddToolbarItem: ToolbarContent {
        let store: HouseholdStore
        /// What this screen is about.
        var kind = QuickAddKind.expense

        var body: some ToolbarContent {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.quickAdd(kind)
                } label: {
                    Label("Hızlı ekle", systemImage: "plus")
                }
                .buttonStyle(.glassProminent)
                // Toolbars always draw this symbol white, which needs the deeper brand orange.
                .tint(Color.monduoAccent)
                .accessibilityHint("Alışveriş, harcama ya da stok ekle")
            }
        }
    }

    extension View {
        /// Hides a money amount; VoiceOver reads "gizli" instead.
        func moneyPrivacy(_ isHidden: Bool) -> some View {
            // `.privacy` only redacts on the lock screen and in widgets; placeholder hides in-app.
            redacted(reason: isHidden ? .placeholder : [])
                .modifier(HiddenAmountAccessibility(isHidden: isHidden))
        }
    }

    /// A title with an amount that disappears while amounts are hidden; the title stays readable.
    struct AmountRow: View {
        @Environment(HouseholdStore.self) private var store
        let title: String
        let value: String

        init(_ title: String, value: String) {
            self.title = title
            self.value = value
        }

        var body: some View {
            RowStack {
                Text(title)
                Spacer(minLength: 8)
                Text(value)
                    .monospacedDigit()
                    .wholeAmount()
                    .moneyPrivacy(store.hidesAmounts)
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// The value of the day a finger is on, above its line in a chart.
    struct ChartCallout: View {
        let date: Date
        let amount: String

        var body: some View {
            VStack(spacing: 2) {
                Text(date, format: .dateTime.day().month())
                    .font(.caption2)
                    .foregroundStyle(Color.monduoSecondaryText)
                Text(amount)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.monduoBackground, in: .rect(cornerRadius: 8))
        }
    }

    struct MemberAvatar: View {
        let member: Member
        @ScaledMetric(relativeTo: .caption) private var size = 22

        var body: some View {
            Text(member.initial)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(member.color, in: .circle)
                // Decorative: capped so it never squeezes the text it sits next to.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .accessibilityLabel(member.name)
        }
    }

    /// Replaces the spoken text of a hidden amount, and leaves visible amounts untouched.
    private struct HiddenAmountAccessibility: ViewModifier {
        let isHidden: Bool

        func body(content: Content) -> some View {
            if isHidden {
                content.accessibilityElement(children: .ignore).accessibilityLabel("Tutar gizli")
            } else {
                content
            }
        }
    }

    /// A plain button that looks the same when disabled, for rows that report something already
    /// done: the system's dimming makes their text too faint to read.
    struct UndimmedButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
        }
    }

    extension ButtonStyle where Self == UndimmedButtonStyle {
        static var undimmed: UndimmedButtonStyle { .init() }
    }
#endif
