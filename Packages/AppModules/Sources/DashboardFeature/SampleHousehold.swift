#if DEBUG
    import Core
    import SwiftUI

    extension HouseholdStore {
        /// A household as the server creates it: one member, the usual categories, nothing else.
        static func justCreated() -> HouseholdStore {
            let store = HouseholdStore(
                householdName: "Yılmaz Ailesi",
                members: [Member(name: "Elif", role: "Sahip", color: .indigo)])
            store.categories = [
                ("Market", "cart", "#298C6B"), ("Faturalar", "bolt", "#C7731F"),
                ("Ulaşım", "car", "#2970BD"), ("Eğlence", "popcorn", "#8554BF"),
                ("Sağlık", "cross.case", "#CC404D"), ("Ev", "sofa", "#80664D"),
            ].map {
                BudgetCategory(
                    name: $0.0, symbol: $0.1, color: Color(hex: $0.2), spent: 0, limit: 0)
            }
            return store
        }

        /// A made-up family for running the app without a backend, for previews and for tests.
        static func sample() -> HouseholdStore {
            let elif = Member(name: "Elif", role: HouseholdRole.owner.title, color: .indigo)
            let can = Member(
                name: "Can", role: HouseholdRole.member.title,
                color: Color(red: 0.70, green: 0.33, blue: 0.10))
            let deniz = Member(
                name: "Deniz", role: String(localized: "Çocuk rolü"),
                color: Color(red: 0.08, green: 0.45, blue: 0.47),
                isAdult: false)
            let store = HouseholdStore(householdName: "Yılmaz Ailesi", members: [elif, can, deniz])
            store.isSample = true
            // `-hidesSampleNotice YES` for the store screenshots.
            store.showsSampleNotice = !UserDefaults.standard.bool(forKey: "hidesSampleNotice")

            let calendar = Calendar.current
            func days(_ value: Int) -> Date {
                calendar.date(byAdding: .day, value: value, to: .now) ?? .now
            }
            func months(_ value: Int) -> Date {
                calendar.date(byAdding: .month, value: value, to: .now) ?? .now
            }

            let detergent = StockItem(
                name: "Bulaşık deterjanı", quantity: 1, unit: "adet", minimum: 1, place: "Mutfak",
                symbol: "drop")
            let laundry = StockItem(
                name: "Çamaşır deterjanı", quantity: 2, unit: "kutu", minimum: 1, place: "Banyo",
                symbol: "washer")
            let batteries = StockItem(
                name: "AA pil", quantity: 2, unit: "adet", minimum: 4, place: "Çalışma odası",
                symbol: "battery.50percent")
            let milk = StockItem(
                name: "Süt", quantity: 0, unit: "litre", minimum: 2, place: "Mutfak",
                symbol: "waterbottle")
            store.stock = [
                detergent, laundry, batteries, milk,
                StockItem(
                    name: "Kahve", quantity: 3, unit: "paket", minimum: 1, place: "Mutfak",
                    symbol: "cup.and.saucer"),
                StockItem(
                    name: "Tuvalet kâğıdı", quantity: 12, unit: "rulo", minimum: 6, place: "Banyo",
                    symbol: "scroll"),
                StockItem(
                    name: "Diş macunu", quantity: 1, unit: "adet", minimum: 1, place: "Banyo",
                    symbol: "mouth"),
                StockItem(
                    name: "Çöp torbası", quantity: 30, unit: "adet", minimum: 10, place: "Kiler",
                    symbol: "trash"),
                StockItem(
                    name: "Zeytinyağı", quantity: 1, unit: "şişe", minimum: 1, place: "Kiler",
                    symbol: "flask"),
            ]

            store.shopping = [
                ShoppingEntry(
                    name: "Süt", quantity: "2 litre", category: Aisle.dairy.title, addedBy: can,
                    linkedStockID: milk.id),
                ShoppingEntry(
                    name: "Yumurta", quantity: "15'li", category: Aisle.dairy.title, addedBy: elif),
                ShoppingEntry(
                    name: "Beyaz peynir", quantity: "500 g", category: Aisle.dairy.title,
                    addedBy: elif),
                ShoppingEntry(
                    name: "Domates", quantity: "1 kg", category: Aisle.produce.title, addedBy: can),
                ShoppingEntry(
                    name: "Muz", quantity: "6 adet", category: Aisle.produce.title, addedBy: deniz),
                ShoppingEntry(
                    name: "Bulaşık deterjanı", quantity: "1 adet", category: Aisle.cleaning.title,
                    addedBy: elif, linkedStockID: detergent.id),
                ShoppingEntry(
                    name: "Sünger", quantity: "3'lü", category: Aisle.cleaning.title, addedBy: can),
            ]

            store.belongings = [
                Belonging(
                    name: "HDMI kablo (2 m)", symbol: "cable.connector", room: "Salon",
                    path: ["Salon", "TV ünitesi", "2. çekmece"], purchased: months(-14), price: 249,
                    store: "Teknosa", warrantyEnds: nil, documents: [], maintenance: nil),
                Belonging(
                    name: "Bulaşık makinesi", symbol: "dishwasher", room: "Mutfak",
                    path: ["Mutfak"], purchased: months(-23), price: 18_999, store: "Arçelik",
                    warrantyEnds: days(28), documents: ["Fatura.pdf", "Garanti belgesi.pdf"],
                    maintenance: "Filtre temizliği her ay"),
                Belonging(
                    name: "Klima", symbol: "air.conditioner.horizontal", room: "Salon",
                    path: ["Salon"], purchased: months(-30), price: 27_500, store: "Daikin bayi",
                    warrantyEnds: months(6), documents: ["Fatura.pdf"],
                    maintenance: "Filtre değişimi 6 ayda bir"),
                Belonging(
                    name: "Matkap seti", symbol: "wrench.and.screwdriver", room: "Depo",
                    path: ["Depo", "Sol raf", "Mavi kutu"], purchased: months(-40), price: 3_450,
                    store: "Koçtaş", warrantyEnds: nil, documents: [], maintenance: nil),
                Belonging(
                    name: "Laptop şarj adaptörü", symbol: "powerplug", room: "Çalışma odası",
                    path: ["Çalışma odası", "Masa", "Üst çekmece"], purchased: months(-8),
                    price: 1_899,
                    store: "Apple", warrantyEnds: months(4), documents: ["Fatura.pdf"],
                    maintenance: nil),
                Belonging(
                    name: "Yedek anahtarlar", symbol: "key", room: "Antre",
                    path: ["Antre", "Vestiyer", "Küçük kutu"], purchased: months(-60), price: 0,
                    store: "—", warrantyEnds: nil, documents: [], maintenance: nil),
            ]

            store.expenses = [
                Expense(
                    title: "Migros", category: "Market", amount: 842.50, date: days(0),
                    paidBy: elif, visibility: .household),
                Expense(
                    title: "Elektrik faturası", category: "Faturalar", amount: 1_240,
                    date: days(-2), paidBy: elif, visibility: .household),
                Expense(
                    title: "Akaryakıt", category: "Ulaşım", amount: 2_150, date: days(-3),
                    paidBy: can, visibility: .household),
                Expense(
                    title: "Sinema", category: "Eğlence", amount: 480, date: days(-4), paidBy: can,
                    visibility: .household),
                Expense(
                    title: "Eczane", category: "Sağlık", amount: 365, date: days(-6), paidBy: elif,
                    visibility: .household),
                Expense(
                    title: "Kitap", category: String(localized: "Kişisel"), amount: 320,
                    date: days(-1), paidBy: elif,
                    visibility: .personal),
                Expense(
                    title: "Spor salonu", category: String(localized: "Kişisel"), amount: 1_100,
                    date: days(-9),
                    paidBy: elif, visibility: .personal),
                Expense(
                    title: "Deniz'e doğum günü hediyesi", category: "Eğlence", amount: 900,
                    date: days(-2), paidBy: can, visibility: .partners),
            ]

            store.categories = [
                BudgetCategory(
                    name: "Market", symbol: "cart",
                    color: Color(red: 0.16, green: 0.55, blue: 0.42), spent: 6_240, limit: 8_000),
                BudgetCategory(
                    name: "Faturalar", symbol: "bolt",
                    color: Color(red: 0.78, green: 0.45, blue: 0.12), spent: 3_480, limit: 4_000),
                BudgetCategory(
                    name: "Ulaşım", symbol: "car", color: Color(red: 0.16, green: 0.44, blue: 0.74),
                    spent: 3_900, limit: 5_000),
                BudgetCategory(
                    name: "Eğlence", symbol: "popcorn",
                    color: Color(red: 0.52, green: 0.33, blue: 0.75), spent: 2_050, limit: 2_000),
                BudgetCategory(
                    name: "Sağlık", symbol: "cross.case",
                    color: Color(red: 0.80, green: 0.25, blue: 0.30), spent: 1_210, limit: 2_500),
                BudgetCategory(
                    name: "Ev", symbol: "sofa", color: Color(red: 0.50, green: 0.40, blue: 0.30),
                    spent: 1_540, limit: 3_500),
            ]

            store.incomes = [
                IncomeSource(
                    member: elif, title: String(localized: "Maaş"), amount: 30_000, day: 15),
                IncomeSource(member: can, title: String(localized: "Maaş"), amount: 22_000, day: 1),
            ]

            store.installments = [
                Installment(
                    title: "Buzdolabı", card: "Yapı Kredi", category: "Ev", monthly: 2_000,
                    totalCount: 6),
                Installment(
                    title: "Telefon", card: "Garanti BBVA",
                    category: String(localized: "Elektronik"), monthly: 1_250,
                    totalCount: 12, startedOn: months(-3)),
            ]
            store.subscriptions = [
                Subscription(name: "İnternet", amount: 449, day: 25, symbol: "wifi"),
                Subscription(name: "Netflix", amount: 229.99, day: 29, symbol: "play.tv"),
                Subscription(name: "Spotify Aile", amount: 149.99, day: 3, symbol: "music.note"),
                Subscription(name: "iCloud+", amount: 79.99, day: 12, symbol: "icloud"),
                Subscription(name: "Elektrik (ort.)", amount: 1_240, day: 18, symbol: "bolt"),
            ]
            store.statements = [
                CardStatement(bank: "Yapı Kredi", amount: 8_454, due: days(5)),
                CardStatement(bank: "Garanti BBVA", amount: 3_120, due: days(12)),
            ]
            store.goals = [
                SavingsGoal(
                    name: "Aile tatili", symbol: "beach.umbrella", saved: 5_000, target: 20_000,
                    deadline: months(12)),
                SavingsGoal(
                    name: "Acil durum fonu", symbol: "lifepreserver", saved: 18_000, target: 30_000,
                    deadline: months(8)),
            ]

            store.reminders = [
                Reminder(
                    title: "Klima filtresi", detail: String(localized: "Değişim zamanı"),
                    due: days(2),
                    symbol: "air.conditioner.horizontal"),
                Reminder(
                    title: "Bulaşık makinesi garantisi",
                    detail: String(localized: "Garanti bitiyor"), due: days(28),
                    symbol: "checkmark.shield"),
            ]

            let opened = Calendar.current.startOfDay(for: .now)
            store.accounts = [
                Account(
                    name: "Vadesiz", opening: 21_500, openedOn: opened, ownerID: elif.id,
                    balance: 21_500),
                Account(
                    name: "Cüzdan", kind: .cash, opening: 2_500, openedOn: opened,
                    ownerID: elif.id, balance: 2_500),
                Account(
                    name: "Birikim", kind: .savings, opening: 23_000, openedOn: opened,
                    ownerID: can.id, balance: 23_000),
            ]
            store.monthlyBudget = 25_000
            store.lastMonthSpent = 21_340
            store.lastMonthSamePeriodSpent = 16_150
            store.purchases = ["Ekmek", "Süt", "Yumurta", "Muz", "Kahve"].enumerated().map {
                Purchase(name: $1, count: 9 - $0)
            }
            store.recentSearches = ["Garanti", "AA pil", "Fatura"]
            store.dailySpending = [
                620, 180, 1_240, 0, 950, 310, 2_150, 120, 0, 640, 480, 1_870, 365, 320, 2_190, 460,
                1_380, 2_050, 2_253, 842,
            ]
            let history: [Double] = [19_850, 24_120, 22_480, 20_960, 21_340, 18_420]
            store.monthlyHistory = history.enumerated().map { index, amount in
                let month = months(index - history.count + 1)
                return (month.formatted(.dateTime.month(.abbreviated)), amount)
            }
            store.activity = [
                Activity(
                    member: can, text: String(localized: "listeye Süt ve Domates ekledi"),
                    date: .now.addingTimeInterval(-60 * 25)),
                Activity(
                    member: elif, text: String(localized: "Migros alışverişini kaydetti"),
                    date: .now.addingTimeInterval(-60 * 60 * 3)),
                Activity(
                    member: deniz, text: String(localized: "Muz ekledi"),
                    date: .now.addingTimeInterval(-60 * 60 * 20)),
            ]
            return store
        }
    }
#endif
