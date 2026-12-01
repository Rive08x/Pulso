import SwiftUI
import PulsoCore

/// Food on the wrist: 1 tap for what you usually eat, dictation for anything else.
struct FoodPage: View {
    @EnvironmentObject var store: AppStore
    @State private var dictated = ""
    @State private var parsed: [ParsedFood] = []
    @State private var showParsed = false
    @State private var toast: String?

    var body: some View {
        let s = store.snapshot
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    macroRing(value: s?.eaten.kcal ?? 0, goal: Double(s?.targets.kcal ?? 2800), text: (s?.eaten.kcal ?? 0).kcalText, label: "de \((s?.targets.kcal ?? 2800).grouped) kcal")
                    macroRing(value: s?.eaten.protein ?? 0, goal: Double(s?.targets.protein ?? 150), text: "\(Int(s?.eaten.protein ?? 0)) g", label: "de \(s?.targets.protein ?? 150) g prot.")
                }
                .frame(maxWidth: .infinity)

                if let meal = store.mealNow {
                    Button {
                        Task {
                            await store.logMeal(meal)
                            flash("\(meal.name) · +\(Int(meal.nutrients.protein)) g prot.")
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("AHORA TOCA · \(meal.clock)").font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundStyle(Palette.food)
                            Text(meal.name).font(.system(size: 15, weight: .bold, design: .rounded))
                            Text(meal.summary).font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary).lineLimit(3)
                            Text("Toca para registrarla · \(Int(meal.nutrients.kcal)) kcal")
                                .font(.system(size: 10, design: .rounded)).foregroundStyle(Palette.food)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if let next = store.todayPlan.next(after: store.minutesNow) {
                    Text("Siguiente: \(next.clock) · \(next.name)").font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary)
                }

                TextField("Dicta lo que comiste", text: $dictated)
                    .onSubmit {
                        parsed = FoodParser.parse(dictated, db: store.foodDatabase)
                        if parsed.isEmpty { flash("No entendí. Prueba: «dos tacos de pastor y una coca»") }
                        dictated = ""
                        showParsed = !parsed.isEmpty
                    }

                Button {
                    quick(FoodLogEntry(foodId: nil, name: "Proteína rápida", portionName: "porción", quantity: 1, grams: 38,
                                       nutrients: Nutrients(kcal: 150, protein: 30, carbs: 3, fat: 2)))
                } label: {
                    Text("+ Proteína 30 g").bold().frame(maxWidth: .infinity)
                }
                .tint(Palette.food)

                if store.state.profile.creatineDaily == true {
                    Button {
                        if !store.creatineToday, let c = store.foodDatabase.items.first(where: { $0.name == "Creatina" }) {
                            quick(FoodLogEntry(item: c, portion: c.defaultPortion, quantity: 1))
                        }
                    } label: {
                        Label(store.creatineToday ? "Creatina lista" : "Creatina 5 g",
                              systemImage: store.creatineToday ? "checkmark.circle.fill" : "circle")
                    }
                    .foregroundStyle(store.creatineToday ? Palette.recovery : .white)
                }
                Text("Lo de siempre").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                ForEach(store.suggestions) { e in
                    Button { quick(e.scaled(to: e.quantity)) } label: { FoodRow(entry: e) }
                }

                if !store.state.presets.isEmpty {
                    NavigationLink { PresetsView() } label: { Label("Mi plan (combos)", systemImage: "square.stack") }
                }
                NavigationLink { FoodSearchView() } label: { Label("Buscar en el menú", systemImage: "magnifyingglass") }
                Button {
                    Task {
                        try? await HK.saveWater(ml: 250)
                        await store.refresh()
                        flash("Agua: \(String(format: "%.2f", (store.snapshot?.waterMl ?? 0) / 1000)) de \(String(format: "%.1f", (store.snapshot?.waterGoalMl ?? 3000) / 1000)) L")
                    }
                } label: { Label("Agua 250 ml", systemImage: "drop.fill") }
                NavigationLink { TodayFoodsView() } label: { Label("Hoy (\(store.todayFoods.count))", systemImage: "list.bullet") }
                NavigationLink { WatchMealPlanView() } label: { Label("Mi plan de hoy", systemImage: "calendar") }
                if Calendar.current.component(.weekday, from: Date()) != 1, Calendar.current.component(.weekday, from: Date()) != 7 {
                    Toggle("Hoy no hay clases", isOn: Binding(get: { store.todayType == .free }, set: { store.setNoSchoolToday($0) }))
                        .font(.system(size: 13, design: .rounded))
                }
            }
        }
        .navigationTitle { Text("Comida").foregroundStyle(Palette.food) }
        .containerBackground(Palette.food.gradient.opacity(0.2), for: .tabView)
        .navigationDestination(isPresented: $showParsed) { ParsedFoodView(items: $parsed) }
        .overlay(alignment: .bottom) {
            if let t = toast {
                Text(t).font(.system(size: 12, design: .rounded)).padding(8)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    func macroRing(value: Double, goal: Double, text: String, label: String) -> some View {
        VStack(spacing: 1) {
            ZStack {
                Ring(progress: goal > 0 ? value / goal : 0, lineWidth: 6, color: Palette.food)
                Text(text).font(.system(size: 11, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6)
            }
            .frame(width: 50, height: 50)
            Text(label).font(.system(size: 9, design: .rounded)).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    func quick(_ e: FoodLogEntry) {
        Task {
            await store.log([e])
            flash("\(e.name) · +\(Int(e.nutrients.protein)) g prot.")
        }
    }

    func flash(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { toast = nil }
        }
    }
}

struct FoodRow: View {
    let entry: FoodLogEntry
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.name).font(.system(size: 14, weight: .semibold, design: .rounded)).lineLimit(1)
                Text(entry.servingText).font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 2)
            Text("\(Int(entry.nutrients.kcal))").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Palette.food)
        }
    }
}

/// What dictation understood, ready to fix and save.
struct ParsedFoodView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Binding var items: [ParsedFood]

    var body: some View {
        List {
            ForEach($items) { $p in
                NavigationLink {
                    PortionEditor(item: p.item, portion: p.portion, quantity: p.quantity, alternatives: p.alternatives) { e, item, portion in
                        p.item = item
                        p.portion = portion
                        p.quantity = e.quantity
                    }
                } label: {
                    FoodRow(entry: p.entry())
                }
            }
            .onDelete { items.remove(atOffsets: $0) }
            Section {
                let total = items.reduce(Nutrients.zero) { $0 + $1.nutrients }
                Text("\(Int(total.kcal)) kcal · \(Int(total.protein)) g proteína").font(.system(size: 13, design: .rounded))
                Button {
                    let entries = items.map { $0.entry() }
                    Task { await store.log(entries) }
                    dismiss()
                } label: {
                    Text("Guardar").bold().frame(maxWidth: .infinity)
                }
                .tint(Palette.food)
            }
        }
        .navigationTitle("Entendí")
    }
}

/// Pick the serving with the crown.
struct PortionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: FoodItem
    @State var portion: Portion
    @State var quantity: Double
    var alternatives: [FoodItem] = []
    let onSave: (FoodLogEntry, FoodItem, Portion) -> Void

    var step: Double { portion == .gram ? 10 : 0.5 }

    var body: some View {
        let e = FoodLogEntry(item: item, portion: portion, quantity: quantity)
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.name).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(Palette.food)
                Text(e.servingText)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .focusable()
                    .digitalCrownRotation($quantity, from: step, through: portion == .gram ? 2000 : 20, by: step,
                                          sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
                Text("\(Int(e.nutrients.kcal)) kcal · \(Int(e.nutrients.protein)) P · \(Int(e.nutrients.carbs)) C · \(Int(e.nutrients.fat)) G")
                    .font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                if item.portions.count > 1 || portion == .gram {
                    Picker("Porción", selection: $portion) {
                        ForEach(item.portions + (item.portions.contains(.gram) ? [] : [Portion.gram]), id: \.self) { p in
                            Text(p == .gram ? "gramos" : "\(p.name) (\(Int(p.grams)) g)").tag(p)
                        }
                    }
                    .onChange(of: portion) { _, p in quantity = p == .gram ? (e.grams / 10).rounded() * 10 : 1 }
                }
                Button {
                    onSave(FoodLogEntry(item: item, portion: portion, quantity: quantity), item, portion)
                    dismiss()
                } label: {
                    Text("Listo").bold().frame(maxWidth: .infinity)
                }
                .tint(Palette.food)
                if !alternatives.isEmpty {
                    Text("¿Era otra cosa?").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                    ForEach(alternatives) { alt in
                        Button(alt.name) {
                            item = alt
                            portion = alt.defaultPortion
                            quantity = 1
                        }
                        .font(.system(size: 13, design: .rounded))
                    }
                }
            }
        }
    }
}

struct FoodSearchView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""

    var body: some View {
        let db = store.foodDatabase
        List {
            TextField("Buscar (dicta o escribe)", text: $query)
            if query.isEmpty {
                ForEach(db.categories, id: \.self) { c in
                    NavigationLink(c) { FoodListView(title: c, items: db.items(in: c)) }
                }
            } else {
                ForEach(db.search(query)) { item in
                    NavigationLink(item.name) { LogItemView(item: item) }
                }
            }
        }
        .navigationTitle("Menú")
    }
}

struct FoodListView: View {
    let title: String
    let items: [FoodItem]
    var body: some View {
        List(items) { item in
            NavigationLink(item.name) { LogItemView(item: item) }
        }
        .navigationTitle(title)
    }
}

struct LogItemView: View {
    @EnvironmentObject var store: AppStore
    let item: FoodItem
    var body: some View {
        PortionEditor(item: item, portion: item.defaultPortion, quantity: 1) { e, _, _ in
            Task { await store.log([e]) }
        }
    }
}

struct PresetsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        List(store.state.presets) { p in
            Button {
                Task { await store.log(p.items) }
                dismiss()
            } label: {
                VStack(alignment: .leading) {
                    Text(p.name).bold()
                    Text("\(Int(p.nutrients.kcal)) kcal · \(Int(p.nutrients.protein)) g prot.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Combos")
    }
}

struct TodayFoodsView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        List {
            ForEach(store.todayFoods) { e in FoodRow(entry: e) }
                .onDelete { idx in
                    let items = idx.map { store.todayFoods[$0] }
                    Task { for e in items { await store.deleteFood(e) } }
                }
            if store.todayFoods.isEmpty { Text("Nada todavía.").foregroundStyle(.secondary) }
        }
        .navigationTitle("Hoy")
    }
}

/// Today's meals from your plan, with a check on what you already logged.
struct WatchMealPlanView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        let eaten = Set(store.todayFoods.map(\.name))
        List {
            Section(store.todayType.label) {
                ForEach(store.todayPlan.slots) { slot in
                    let done = !slot.items.isEmpty && slot.items.allSatisfy { eaten.contains($0.name) }
                    Button {
                        if !done { Task { await store.logMeal(slot) } }
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack {
                                Text("\(slot.clock) \(slot.name)").font(.system(size: 14, weight: .semibold, design: .rounded))
                                Spacer()
                                Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? Palette.recovery : .secondary)
                            }
                            Text(slot.summary).font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary).lineLimit(3)
                        }
                    }
                }
            }
        }
        .navigationTitle("Mi plan")
    }
}
