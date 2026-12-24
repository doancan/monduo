#if os(iOS)
    import Charts
    import Core
    import DesignSystem
    import SwiftUI

    /// Today as a dashboard: the month's money, the household's open loops, what is coming up and
    /// what the family just did. Every tile is a shortcut into the tab that owns it.
    struct TodayView: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dynamicTypeSize) private var typeSize
        @Binding var selection: MainTabs.Tab
        @Binding var homeMode: HomeInventoryView.Mode
        @Environment(HouseholdSession.self) private var session: HouseholdSession?
        @State private var isFamilyPresented = false
        @State private var isBudgetPresented = false
        @State private var isSettingsPresented = false
        @State private var isPaymentsPresented = false
        @State private var isCategoriesPresented = false

        private var columns: [GridItem] {
            let count = typeSize.isAccessibilitySize ? 1 : 2
            return Array(
                repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: count)
        }

        private var stockDetail: String {
            let empty = store.lowStock.filter { $0.quantity == 0 }.count
            if store.stock.isEmpty { return String(localized: "Henüz ürün yok") }
            return empty > 0
                ? String(localized: "\(empty) ürün bitti") : String(localized: "Minimumda olanlar")
        }

        var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 16) {
                        if store.isSample {
                            Notice(
                                text: String(localized: "Örnek veri. Girdikleriniz kaydedilmez."),
                                symbol: "info.circle")
                        }
                        if session?.isOffline ?? false {
                            Notice(
                                text: String(
                                    localized:
                                        "Sunucuya ulaşılamıyor. Değişiklikler bağlanınca gönderilir."
                                ),
                                symbol: "wifi.slash")
                        }
                        if session?.cannotSave ?? false {
                            Notice(
                                text: String(
                                    localized:
                                        "Değişiklikler bu telefona kaydedilemiyor. Depolama alanı açın ve gönderilene kadar uygulamayı kapatmayın."
                                ),
                                symbol: "externaldrive.badge.exclamationmark")
                        }
                        if !store.isSample, !store.isSetupCardDismissed,
                            !HouseholdStore.SetupStep.allCases.allSatisfy(store.isDone)
                        {
                            SetupCard { step in
                                switch step {
                                case .invite: isFamilyPresented = true
                                case .list: selection = .shopping
                                case .budget: isBudgetPresented = true
                                }
                            }
                        }
                        BudgetCard { selection = .budget }
                            .onTapGesture { selection = .budget }

                        LazyVGrid(columns: columns, spacing: 12) {
                            StatTile(
                                symbol: "cart", tint: .monduoAccentText,
                                value: String(
                                    localized:
                                        "\(store.shopping.filter { !$0.isInCart }.count) ürün"),
                                title: String(localized: "Alışveriş listesi"),
                                detail: store.shopping.isEmpty
                                    ? String(localized: "Liste boş")
                                    : String(
                                        localized:
                                            "\(Set(store.shopping.map(\.addedBy)).count) kişi ekledi"
                                    )
                            ) { selection = .shopping }
                            StatTile(
                                symbol: "shippingbox", tint: Color.monduoWarning,
                                value: String(localized: "\(store.lowStock.count) azalan"),
                                title: String(localized: "Stok"),
                                detail: stockDetail
                            ) {
                                homeMode = .stock
                                selection = .home
                            }
                            StatTile(
                                isMoney: true,
                                symbol: "calendar.badge.clock", tint: .monduoAccentText,
                                value: store.upcomingTotal.formatted(
                                    .wholeLira),
                                title: String(localized: "Yaklaşan ödemeler"),
                                detail:
                                    store.payments.first.map {
                                        $0.isOverdue(on: .now)
                                            ? String(
                                                localized:
                                                    "\(store.payments.count) ödeme · gecikmiş var")
                                            : String(
                                                localized:
                                                    "\(store.payments.count) ödeme · ilki \($0.due.formatted(.relative(presentation: .named)))"
                                            )
                                    } ?? String(localized: "Ödeme yok")
                            ) { isPaymentsPresented = true }
                            StatTile(
                                symbol: "chart.bar.xaxis", tint: Color.monduoWarning,
                                value: store.watchedCategories.first.map {
                                    $0.ratio.formatted(.percent.precision(.fractionLength(0)))
                                } ?? String(localized: "Yolunda"),
                                title: store.watchedCategories.first.map {
                                    String(localized: "\($0.name.localizedIfBuiltIn) limiti")
                                }
                                    ?? String(localized: "Kategoriler"),
                                detail: store.watchedCategories.count > 1
                                    ? String(
                                        localized:
                                            "+\(store.watchedCategories.count - 1) kategori %80 üzerinde"
                                    )
                                    : String(localized: "Limitlere göre")
                            ) { isCategoriesPresented = true }
                        }

                        if !store.lowStock.isEmpty {
                            LowStockCard {
                                homeMode = .stock
                                selection = .home
                            }
                        }
                        if !store.upcoming.isEmpty {
                            UpcomingCard { event in
                                // What costs money is a payment; the rest are warranties.
                                if event.amount == nil {
                                    homeMode = .belongings
                                    selection = .home
                                } else {
                                    isPaymentsPresented = true
                                }
                            }
                        }
                        if !store.activity.isEmpty { ActivityCard() }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                }
                .monduoScreen()
                .refreshable { await session?.refresh() }
                .navigationTitle("Bugün")
                .navigationSubtitle(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Ayarlar", systemImage: "gearshape") { isSettingsPresented = true }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isFamilyPresented = true
                        } label: {
                            // Title + symbol so the item still reads when bars move to the side on iPhone Duo.
                            Label("Aile", systemImage: "person.2")
                        }
                    }
                    QuickAddToolbarItem(store: store)
                }
                .sheet(isPresented: $isFamilyPresented) {
                    FamilySheet()
                }
                .sheet(isPresented: $isSettingsPresented) {
                    SettingsSheet()
                }
                .sheet(isPresented: $isBudgetPresented) {
                    BudgetEditor()
                }
                .navigationDestination(isPresented: $isPaymentsPresented) { PaymentsView() }
                .navigationDestination(isPresented: $isCategoriesPresented) { CategoriesView() }
            }
        }
    }

    /// One quiet line above the dashboard about where its data stands.
    private struct Notice: View {
        let text: String
        let symbol: String

        var body: some View {
            Label(text, systemImage: symbol)
                .font(.footnote)
                .foregroundStyle(Color.monduoSecondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Budget

    private struct BudgetCard: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dynamicTypeSize) private var typeSize
        @State private var selectedDay: Date?
        let open: () -> Void

        var body: some View {
            DashboardCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 8) {
                        // Side by side when it fits; stacked in large text so no word breaks.
                        // A button, because VoiceOver and Voice Control do not find a tap on the card.
                        Button(action: open) {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 8) { title }
                                VStack(alignment: .leading, spacing: 8) { title }
                            }
                            .frame(minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Bütçe sekmesini açar")
                        .layoutPriority(1)
                        Spacer(minLength: 0)
                        hideAmountsButton
                    }

                    amounts
                        .moneyPrivacy(store.hidesAmounts)

                    Text("\(store.daysLeftInMonth) gün kaldı")
                        .font(.footnote)
                        .foregroundStyle(Color.monduoSecondaryText)

                    if store.isFresh {
                        GhostChart()
                            .frame(height: 120)
                    } else {
                        SpendingPaceChart(selectedDay: $selectedDay)
                            .frame(height: typeSize.isAccessibilitySize ? 200 : 140)
                            .moneyPrivacy(store.hidesAmounts)
                    }

                    Label {
                        Text(paceSummary)
                            .moneyPrivacy(store.hidesAmounts)
                    } icon: {
                        Image(
                            systemName: isUnderPlan ? "checkmark.circle" : "exclamationmark.circle"
                        )
                        .foregroundStyle(isUnderPlan ? Color.monduoIncome : Color.monduoWarning)
                    }
                    .font(.subheadline)
                }
            }
            .accessibilityElement(children: .contain)
        }

        @ViewBuilder
        private var title: some View {
            Text("\(store.monthName.capitalized(with: .current)) bütçesi")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.monduoSecondaryText)
            if !store.isFresh, store.monthlyBudget > 0 { StatusPill(isOnTrack: isUnderPlan) }
        }

        private var hideAmountsButton: some View {
            Button {
                withAnimation { store.hidesAmounts.toggle() }
            } label: {
                Label(
                    store.hidesAmounts ? "Tutarları göster" : "Tutarları gizle",
                    systemImage: store.hidesAmounts ? "eye.slash" : "eye"
                )
                .labelStyle(.iconOnly)
                .foregroundStyle(Color.monduoSecondaryText)
                .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
        }

        private var isUnderPlan: Bool {
            store.monthlyBudget == 0 || store.spentThisMonth <= store.plannedByToday
        }

        private var paceSummary: String {
            if store.isFresh {
                return String(
                    localized:
                        "Harcama girdikçe ayın gidişatı ve günlük harcama payınız burada görünür.")
            }
            if store.monthlyBudget == 0 {
                return String(
                    localized: "Aylık bütçenizi belirleyince plana göre durumunuz burada görünür.")
            }
            let difference = abs(
                NSDecimalNumber(decimal: store.plannedByToday - store.spentThisMonth).doubleValue)
            let amount = difference.formatted(.wholeLira)
            // The same number as on the Finans tab.
            let daily = store.dailyAllowance.formatted(
                .wholeLira)
            let pace =
                isUnderPlan
                ? String(localized: "Planın \(amount) altındasınız.")
                : String(localized: "Planın \(amount) üzerindesiniz.")
            let allowance =
                store.tracksCash && !store.incomes.isEmpty
                ? String(localized: "Sonraki maaşa kadar günde \(daily) harcanabilir.")
                : String(localized: "Ay sonuna kadar günde \(daily) harcanabilir.")
            return "\(pace) \(allowance)"
        }

        private var amounts: some View {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    spent
                    if store.monthlyBudget > 0 { limit }
                }
                VStack(alignment: .leading, spacing: 2) {
                    spent
                    if store.monthlyBudget > 0 { limit }
                }
            }
        }

        private var spent: some View {
            Text(
                store.spentThisMonth.formatted(.wholeLira)
            )
            .font(.largeTitle.weight(.semibold))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
        }

        private var limit: some View {
            Text(
                "/ \(store.monthlyBudget.formatted(.wholeLira))"
            )
            .font(.title3)
            .foregroundStyle(Color.monduoSecondaryText)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
        }
    }

    /// Cumulative spending against an even pace to the monthly budget. One unit (₺), one axis.
    private struct SpendingPaceChart: View {
        @Environment(HouseholdStore.self) private var store
        @Binding var selectedDay: Date?

        /// The 1st, 11th and 21st: a label on the 31st would be cut off at the edge.
        private var axisDays: [Date] {
            guard let start = store.budgetPace.first?.day else { return [] }
            return [0, 10, 20].compactMap {
                Calendar.current.date(byAdding: .day, value: $0, to: start)
            }
        }

        var body: some View {
            let points = store.cumulativeSpending
            let budget = NSDecimalNumber(decimal: store.monthlyBudget).doubleValue
            let selected = selectedDay.flatMap { day in
                points.first { Calendar.current.isDate($0.day, inSameDayAs: day) }
            }

            Chart {
                ForEach(store.budgetPace, id: \.day) { point in
                    LineMark(
                        x: .value("Gün", point.day, unit: .day), y: .value("Tutar", point.amount),
                        series: .value("Seri", "Plan")
                    )
                    .foregroundStyle(Color.secondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                }
                ForEach(points, id: \.day) { point in
                    AreaMark(
                        x: .value("Gün", point.day, unit: .day), y: .value("Tutar", point.amount)
                    )
                    .foregroundStyle(Color.monduoAccentText.opacity(0.12))
                    LineMark(
                        x: .value("Gün", point.day, unit: .day), y: .value("Tutar", point.amount),
                        series: .value("Seri", "Harcama")
                    )
                    .foregroundStyle(Color.monduoAccentText)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
                if let selected {
                    RuleMark(x: .value("Gün", selected.day, unit: .day))
                        .foregroundStyle(Color.secondary.opacity(0.4))
                        .annotation(
                            position: .top, overflowResolution: .init(x: .fit, y: .disabled)
                        ) {
                            VStack(spacing: 2) {
                                Text(selected.day, format: .dateTime.day().month())
                                    .font(.caption2)
                                    .foregroundStyle(Color.monduoSecondaryText)
                                Text(
                                    selected.amount,
                                    format: .wholeLira
                                )
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.monduoBackground, in: .rect(cornerRadius: 8))
                        }
                    PointMark(
                        x: .value("Gün", selected.day, unit: .day),
                        y: .value("Tutar", selected.amount)
                    )
                    .foregroundStyle(Color.monduoAccentText)
                    .symbolSize(60)
                }
            }
            .redrawnOnThemeChange()
            .chartXSelection(value: $selectedDay)
            .chartLegend(.hidden)
            .chartYAxis {
                AxisMarks(position: .trailing, values: [0, budget / 2, budget]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount.thousandsLabel)
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: axisDays) {
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .chartOverlay { _ in
                // Legend as plain text so identity never depends on color alone.
                HStack(spacing: 12) {
                    LegendKey(label: String(localized: "Harcama"), dashed: false)
                    LegendKey(label: String(localized: "Plan"), dashed: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .allowsHitTesting(false)
            }
            // Axis text is capped so labels never collide; the values are read out in full below.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .accessibilityLabel("Ay içi kümülatif harcama")
            .accessibilityValue(
                "Bugüne kadar \(store.spentThisMonth.lira), plan \(store.plannedByToday.lira)")
        }
    }

    private struct LegendKey: View {
        let label: String
        let dashed: Bool

        var body: some View {
            HStack(spacing: 4) {
                Capsule()
                    .stroke(
                        dashed ? Color.secondary : Color.monduoAccentText,
                        style: StrokeStyle(lineWidth: 2, dash: dashed ? [3, 3] : [])
                    )
                    .frame(width: 14, height: 2)
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(Color.monduoSecondaryText)
            }
        }
    }

    /// "Yolunda" / "Plan üstünde": state in words and an icon, never colour alone.
    private struct StatusPill: View {
        let isOnTrack: Bool

        var body: some View {
            Label(
                isOnTrack ? "Yolunda" : "Plan üstünde",
                systemImage: isOnTrack ? "checkmark.circle.fill" : "arrow.up.right.circle.fill"
            )
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(isOnTrack ? Color.monduoIncome : Color.monduoWarning)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                (isOnTrack ? Color.monduoIncome : Color.monduoWarning).opacity(0.14), in: .capsule
            )
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }

    /// Placeholder bars for a month with no spending yet.
    private struct GhostChart: View {
        var body: some View {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach([0.25, 0.4, 0.3, 0.55, 0.45, 0.7, 0.5, 0.65, 0.35, 0.6], id: \.self) {
                    height in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.secondary.opacity(0.14))
                        .frame(height: 110 * height)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .accessibilityHidden(true)
        }
    }

    /// First-run checklist: the three things that make the app useful, each one tap away.
    private struct SetupCard: View {
        @Environment(HouseholdStore.self) private var store
        let open: (HouseholdStore.SetupStep) -> Void

        private func text(for step: HouseholdStore.SetupStep) -> (title: String, detail: String) {
            switch step {
            case .invite:
                (
                    String(localized: "Ailenizi davet edin"),
                    String(localized: "Liste ve bütçeyi ailenizle birlikte kullanın")
                )
            case .list:
                (
                    String(localized: "İlk ürününüzü ekleyin"),
                    String(localized: "Alışveriş listesi evdeki herkese açık")
                )
            case .budget:
                (
                    String(localized: "Aylık bütçenizi belirleyin"),
                    String(localized: "Harcadıkça ayın gidişatını görürsünüz")
                )
            }
        }

        var body: some View {
            let steps = HouseholdStore.SetupStep.allCases
            let done = steps.filter(store.isDone).count
            DashboardCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Evinizi kurun")
                            .font(.title3.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text("\(done)/\(steps.count)")
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(Color.monduoSecondaryText)
                    }
                    ProgressView(value: Double(done), total: Double(steps.count))
                    ForEach(steps, id: \.self) { step in
                        let isDone = store.isDone(step)
                        let text = text(for: step)
                        Button {
                            open(step)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(
                                        isDone ? Color.monduoAccentText : Color.monduoSecondaryText
                                    )
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(text.title)
                                        .strikethrough(isDone)
                                        .foregroundStyle(
                                            isDone
                                                ? Color.monduoSecondaryText
                                                : Color.monduoPrimaryText)
                                    Text(text.detail)
                                        .font(.subheadline)
                                        .multilineTextAlignment(.leading)
                                        .foregroundStyle(Color.monduoSecondaryText)
                                }
                                Spacer(minLength: 8)
                                if !isDone {
                                    Image(systemName: "chevron.right")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(Color.monduoSecondaryText)
                                        .accessibilityHidden(true)
                                }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.undimmed)
                        .disabled(isDone)
                        .accessibilityValue(isDone ? "Tamamlandı" : "Yapılacak")
                    }
                    // Someone who lives alone has no one to invite; the card can go for good.
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Yalnız yaşıyorsanız bu kart bir daha görünmez.")
                            .font(.footnote)
                            .foregroundStyle(Color.monduoSecondaryText)
                        Button("Bu kartı kapat") { store.dismissSetupCard() }
                            .monduoAction()
                    }
                }
            }
        }
    }

    // MARK: - Tiles and cards

    /// A surface for one dashboard block. Solid grouped background: cards are content, not glass.
    struct DashboardCard<Content: View>: View {
        @ViewBuilder var content: Content

        var body: some View {
            content
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.monduoSurface, in: .rect(cornerRadius: 22))
        }
    }

    private struct StatTile: View {
        @Environment(HouseholdStore.self) private var store
        var isMoney = false
        let symbol: String
        let tint: Color
        let value: String
        let title: String
        let detail: String
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: symbol)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(tint)
                            .accessibilityHidden(true)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.monduoSecondaryText)
                            .accessibilityHidden(true)
                    }
                    Text(value)
                        .moneyPrivacy(isMoney && store.hidesAmounts)
                        .font(.title.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.monduoPrimaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.monduoPrimaryText)
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(Color.monduoSecondaryText)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
                .background(Color.monduoSurface, in: .rect(cornerRadius: 22))
                .contentShape(.rect(cornerRadius: 22))
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                "\(title): \(isMoney && store.hidesAmounts ? String(localized: "Tutar gizli") : value). \(detail)"
            )
        }
    }

    private struct CardHeader: View {
        let title: String

        var body: some View {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private struct LowStockCard: View {
        @Environment(HouseholdStore.self) private var store
        let showAll: () -> Void

        var body: some View {
            DashboardCard {
                VStack(alignment: .leading, spacing: 12) {
                    CardHeader(title: String(localized: "Azalanlar"))
                    ForEach(store.lowStock.prefix(3)) { item in
                        let onList = store.isOnList(item)
                        Button {
                            withAnimation { store.addToList(item) }
                        } label: {
                            HStack(spacing: 12) {
                                IconBadge(symbol: item.symbol, tint: Color.monduoWarning)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .foregroundStyle(Color.monduoPrimaryText)
                                    Text(
                                        item.quantity == 0
                                            ? "Bitti · \(item.place)"
                                            : "\(String.counted(item.quantity, unit: item.unit)) kaldı · \(item.place)"
                                    )
                                    .font(.subheadline)
                                    .foregroundStyle(Color.monduoSecondaryText)
                                }
                                Spacer(minLength: 8)
                                Label(
                                    onList ? "Listede" : "Listeye ekle",
                                    systemImage: onList
                                        ? "checkmark.circle.fill" : "cart.badge.plus"
                                )
                                .labelStyle(.iconOnly)
                                .font(.title3)
                                .foregroundStyle(
                                    onList ? Color.monduoSecondaryText : Color.monduoAccentText
                                )
                                .frame(minWidth: 44, minHeight: 44)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.undimmed)
                        .disabled(onList)
                        .accessibilityLabel(
                            onList ? "\(item.name), listede" : "\(item.name) listeye ekle"
                        )
                        .sensoryFeedback(.success, trigger: onList)
                    }
                    if store.lowStock.count > 3 {
                        Button("+\(store.lowStock.count - 3) ürün daha", action: showAll)
                            .font(.footnote)
                            .monduoAction()
                            .frame(minHeight: 44)
                    }
                }
            }
        }
    }

    private struct UpcomingCard: View {
        @Environment(HouseholdStore.self) private var store
        let open: (HouseholdStore.UpcomingEvent) -> Void

        var body: some View {
            DashboardCard {
                VStack(alignment: .leading, spacing: 12) {
                    CardHeader(title: String(localized: "Yaklaşanlar"))
                    ForEach(store.upcoming) { event in
                        Button {
                            open(event)
                        } label: {
                            RowStack {
                                DateChip(date: event.date)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(event.title)
                                    Text(event.detail)
                                        .font(.subheadline)
                                        .foregroundStyle(Color.monduoSecondaryText)
                                }
                                Spacer(minLength: 8)
                                if let amount = event.amount {
                                    Text(amount.lira)
                                        .monospacedDigit()
                                        .moneyPrivacy(store.hidesAmounts)
                                }
                            }
                            .contentShape(.rect)
                            .accessibilityElement(children: .combine)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private struct DateChip: View {
        let date: Date

        var body: some View {
            VStack(spacing: 0) {
                Text(date, format: .dateTime.day())
                    .font(.headline)
                    .monospacedDigit()
                Text(date, format: .dateTime.month(.abbreviated))
                    .font(.caption2.weight(.medium))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.monduoSecondaryText)
            }
            .frame(minWidth: 40)
            .padding(.vertical, 6)
            .background(Color.monduoBackground, in: .rect(cornerRadius: 10))
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
    }

    private struct ActivityCard: View {
        @Environment(HouseholdStore.self) private var store

        var body: some View {
            DashboardCard {
                VStack(alignment: .leading, spacing: 12) {
                    CardHeader(title: String(localized: "Ailede son hareketler"))
                    ForEach(store.activity) { activity in
                        HStack(alignment: .top, spacing: 12) {
                            MemberAvatar(member: activity.member)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(
                                    "\(Text(activity.member.name).fontWeight(.semibold)) \(activity.text)"
                                )
                                Text(activity.date, format: .relative(presentation: .named))
                                    .font(.footnote)
                                    .foregroundStyle(Color.monduoSecondaryText)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
#endif
