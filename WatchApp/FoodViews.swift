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
                        let r = FoodParser.parseDetailed(dictated, db: store.foodDatabase)
                        parsed = r.found
                        if !r.missing.isEmpty {
                            store.state.unknownFoods.append(contentsOf: r.missing.map { PendingFood(text: $0) })
                            for t in r.missing { Sync.shared.send(unknownFood: t) }
                            flash("No tengo «\(r.missing.joined(separator: ", "))»: lo guardé para agregarlo.")
                        }
                        dictated = ""
                        showParsed = !parsed.isEmpty
                    }
                Text("O dile a Siri: «Anota comida en Pulso»").font(.system(size: 10, design: .rounded)).foregroundStyle(.secondary)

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
                NavigationLink { SuggestionsView() } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Label("¿Qué como?", systemImage: "sparkles")
                        Text("Ideas para lo que te falta").font(.system(size: 10, design: .rounded)).foregroundStyle(.secondary)
                    }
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
                NavigationLink { WeightView(kg: store.state.profile.weightKg) } label: { Label("Peso de hoy", systemImage: "scalemass") }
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
                    VStack(alignment: .leading, spacing: 1) {
                        FoodRow(entry: p.entry())
                        Text(p.entry().nutrients.macroLine).font(.system(size: 10, design: .rounded)).foregroundStyle(.secondary)
                        if !p.alternatives.isEmpty {
                            Text("Toca para ver \(p.alternatives.count) opciones más").font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(Palette.food)
                        }
                    }
                }
            }
            .onDelete { items.remove(atOffsets: $0) }
            Section {
                let total = items.reduce(Nutrients.zero) { $0 + $1.nutrients }
                Text(total.macroLine).font(.system(size: 12, design: .rounded))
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
                    Text("¿Era otra cosa? (\(alternatives.count) opciones)").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                    ForEach(alternatives) { alt in
                        Button {
                            item = alt
                            portion = alt.defaultPortion
                            quantity = 1
                        } label: { FoodItemRow(item: alt) }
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
                let results = db.search(query)
                Text("\(results.count) resultados").font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                ForEach(results) { item in
                    NavigationLink { LogItemView(item: item) } label: { FoodItemRow(item: item) }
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
            NavigationLink { LogItemView(item: item) } label: { FoodItemRow(item: item) }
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

/// A food with its macros per default serving: P = proteína, C = carbohidratos, G = grasa.
struct FoodItemRow: View {
    let item: FoodItem
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(item.name).font(.system(size: 14, weight: .semibold, design: .rounded)).lineLimit(2)
            Text(item.macroLine).font(.system(size: 10.5, design: .rounded)).foregroundStyle(.secondary)
            Text("por \(item.defaultPortion.name) (\(Int(item.defaultPortion.grams)) g)").font(.system(size: 9.5, design: .rounded)).foregroundStyle(.tertiary)
        }
    }
}

/// Meals sized to what is still missing today. Everything is calculated on the watch.
struct SuggestionsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let left = store.remainingToday
        let ideas = store.mealSuggestions
        List {
            Section {
                Text("Te faltan \(Int(left.kcal).grouped) kcal").font(.system(size: 15, weight: .heavy, design: .rounded))
                Text("\(Int(left.protein)) g proteína · \(Int(left.carbs)) g carbs · \(Int(left.fat)) g grasa")
                    .font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
            }
            if ideas.isEmpty {
                Text(left.kcal < 120 ? "Ya llegaste a tu meta de hoy." : "Abre Pulso un momento para leer tus datos.")
                    .font(.system(size: 13, design: .rounded)).foregroundStyle(.secondary)
            }
            ForEach(ideas) { s in
                NavigationLink { SuggestionDetail(s: s) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.idea.name).font(.system(size: 14, weight: .semibold, design: .rounded)).lineLimit(2)
                        Text(s.nutrients.macroLine).font(.system(size: 10.5, design: .rounded)).foregroundStyle(Palette.food)
                        Text(s.portionText).font(.system(size: 10, design: .rounded)).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("¿Qué como?")
    }
}

struct SuggestionDetail: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let s: MealSuggestion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 5) {
                Text(s.idea.name).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(Palette.food)
                ForEach(s.items) { e in
                    HStack(alignment: .top) {
                        Text(e.name).lineLimit(2)
                        Spacer(minLength: 4)
                        Text(e.servingText).foregroundStyle(.secondary)
                    }
                    .font(.system(size: 12, design: .rounded))
                }
                Text(s.nutrients.macroLine).font(.system(size: 12, weight: .bold, design: .rounded))
                Text(s.coverText).font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                Button {
                    Task { await store.log(s.items) }
                    dismiss()
                } label: {
                    Text("Me lo comí").bold().frame(maxWidth: .infinity)
                }
                .tint(Palette.food)
            }
        }
    }
}

/// Morning weigh-in with the crown; goes to Salud and drives the "sube de nivel" rule.
struct WeightView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State var kg: Double

    var body: some View {
        VStack(spacing: 6) {
            Text("Peso en ayunas").font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary)
            Text(String(format: "%.1f kg", kg))
                .font(.system(size: 34, weight: .heavy, design: .rounded)).monospacedDigit()
                .focusable()
                .digitalCrownRotation($kg, from: 30, through: 200, by: 0.1, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
            if let a = store.snapshot?.levelAdvice {
                Text(a).font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            Button {
                Task { await store.logWeight((kg * 10).rounded() / 10) }
                dismiss()
            } label: {
                Text("Guardar").bold().frame(maxWidth: .infinity)
            }
            .tint(Palette.energy)
        }
        .navigationTitle("Peso")
    }
}
