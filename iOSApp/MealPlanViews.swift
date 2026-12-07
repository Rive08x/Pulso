import SwiftUI
import PulsoCore

/// Top of the Comida tab: today's plan, "no hay clases", reminders, and the editors.
struct MealPlanSection: View {
    @EnvironmentObject var store: AppStore
    @State private var addingDay = false
    @State private var newDay = Date()

    var body: some View {
        let eaten = Set(store.todayFoods.map(\.name))
        Section {
            ForEach(store.todayPlan.slots) { slot in
                let done = !slot.items.isEmpty && slot.items.allSatisfy { eaten.contains($0.name) }
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(slot.clock) · \(slot.name)").font(.subheadline.bold())
                        Text(slot.summary).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if done {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.recovery)
                    } else {
                        Button("Ya") { Task { await store.logMeal(slot) } }.buttonStyle(.bordered).tint(Palette.food)
                    }
                }
            }
            if Calendar.current.component(.weekday, from: Date()) != 1, Calendar.current.component(.weekday, from: Date()) != 7 {
                Toggle("Hoy no hay clases", isOn: Binding(get: { store.todayType == .free }, set: { store.setNoSchoolToday($0) }))
            }
            Toggle("Recordatorios para comer", isOn: Binding(get: { store.state.mealReminders }, set: { on in
                store.state.mealReminders = on
                Task {
                    if on { _ = await Reminders.requestPermission() }
                    Reminders.schedule(store)
                }
            }))
            NavigationLink("Editar día de escuela (lun–vie)") { MealPlanEditor(type: .school) }
            NavigationLink("Editar día libre (fines y sin clases)") { MealPlanEditor(type: .free) }
            NavigationLink("Días sin clases") { NoSchoolDaysView() }
        } header: {
            Text("Hoy: \(store.todayType.label)")
        } footer: {
            Text("Te llega un aviso a cada hora de comida, también en el reloj. Desde el aviso puedes darle «Ya me lo comí» y se registra solo.")
        }
    }
}

struct NoSchoolDaysView: View {
    @EnvironmentObject var store: AppStore
    @State private var day = Date()

    var body: some View {
        List {
            Section {
                DatePicker("Día", selection: $day, in: Date()..., displayedComponents: .date)
                Button("Marcar sin clases") {
                    store.state.calendar.setNoSchool(day, true)
                    Reminders.schedule(store)
                }
            } footer: {
                Text("Esos días se usa tu plan de día libre: te despiertas más tarde y comes a otras horas.")
            }
            Section("Próximos días sin clases") {
                ForEach(store.state.calendar.noSchool.sorted(), id: \.self) { key in
                    Text(key)
                }
                .onDelete { idx in
                    let keys = store.state.calendar.noSchool.sorted()
                    for i in idx { store.state.calendar.noSchool.remove(keys[i]) }
                    Reminders.schedule(store)
                }
                if store.state.calendar.noSchool.isEmpty { Text("Ninguno").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Días sin clases")
    }
}

struct AddTarget: Identifiable {
    let id: UUID
}

struct MealPlanEditor: View {
    @EnvironmentObject var store: AppStore
    let type: DayType
    @State private var adding: AddTarget?
    @State private var confirmReset = false

    var plan: Binding<MealPlan> { type == .school ? $store.state.schoolPlan : $store.state.freePlan }

    var body: some View {
        let total = plan.wrappedValue.nutrients
        let target = store.state.profile.customTargets ?? store.snapshot?.targets
        List {
            Section {
                LabeledContent("Calorías", value: "\(Int(total.kcal).grouped)" + (target.map { " de \($0.kcal.grouped)" } ?? ""))
                LabeledContent("Proteína", value: "\(Int(total.protein)) g" + (target.map { " de \($0.protein) g" } ?? ""))
                LabeledContent("Carbs · Grasa", value: "\(Int(total.carbs)) g · \(Int(total.fat)) g")
                if let t = target, total.kcal < Double(t.kcal) - 150 {
                    Text("Te faltan \(t.kcal - Int(total.kcal)) kcal para tu meta. Agrega algo o súbele a las porciones.")
                        .font(.footnote).foregroundStyle(Palette.amber)
                }
            }
            ForEach(plan.slots) { $slot in
                Section {
                    HStack {
                        TextField("Nombre", text: $slot.name).font(.headline)
                        DatePicker("", selection: Binding(
                            get: { Calendar.current.startOfDay(for: Date()).addingTimeInterval(TimeInterval(slot.time * 60)) },
                            set: { d in
                                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                                slot.time = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                            }), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    }
                    ForEach($slot.items) { $item in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(item.name)
                                Text(item.servingText).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Stepper("", onIncrement: { item = item.scaled(to: item.quantity + step(item)) },
                                    onDecrement: { item = item.scaled(to: max(step(item), item.quantity - step(item))) })
                                .labelsHidden()
                            Text("\(Int(item.nutrients.kcal))").monospacedDigit().foregroundStyle(Palette.food).frame(width: 44, alignment: .trailing)
                        }
                    }
                    .onDelete { slot.items.remove(atOffsets: $0) }
                    Button { adding = AddTarget(id: slot.id) } label: { Label("Agregar alimento", systemImage: "plus") }
                    Toggle("Recordatorio", isOn: $slot.remind)
                } header: {
                    Text("\(slot.clock) · \(Int(slot.nutrients.kcal)) kcal · \(Int(slot.nutrients.protein)) g prot.")
                }
            }
            .onDelete { plan.wrappedValue.slots.remove(atOffsets: $0) }
            Section {
                Button("Agregar otra comida") {
                    plan.wrappedValue.slots.append(MealSlot(time: 18 * 60, name: "Colación", items: []))
                }
                Button("Volver al plan sugerido", role: .destructive) { confirmReset = true }
            }
        }
        .navigationTitle(type.label)
        .sheet(item: $adding) { target in
            FoodPickerSheet { entry in
                if let i = plan.wrappedValue.slots.firstIndex(where: { $0.id == target.id }) {
                    plan.wrappedValue.slots[i].items.append(entry)
                }
            }
        }
        .confirmationDialog("¿Regresar al plan que te armé?", isPresented: $confirmReset) {
            Button("Sí, regresar", role: .destructive) {
                plan.wrappedValue = type == .school ? PlanDefaults.schoolDay() : PlanDefaults.freeDay()
            }
        }
        .onDisappear {
            plan.wrappedValue.slots.sort { $0.time < $1.time }
            Reminders.schedule(store)
        }
    }

    func step(_ e: FoodLogEntry) -> Double { e.portionName == "g" ? 10 : (e.quantity < 1 ? 0.25 : 0.5) }
}

/// Search the menu and pick a serving, for building your plan.
struct FoodPickerSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    let onPick: (FoodLogEntry) -> Void

    var body: some View {
        NavigationStack {
            List {
                let db = store.foodDatabase
                if query.isEmpty {
                    ForEach(db.categories, id: \.self) { c in
                        Section(c) {
                            ForEach(db.items(in: c)) { item in
                                NavigationLink(item.name) { PortionForm(item: item) { onPick($0); dismiss() } }
                            }
                        }
                    }
                } else {
                    ForEach(db.search(query, limit: 25)) { item in
                        NavigationLink(item.name) { PortionForm(item: item) { onPick($0); dismiss() } }
                    }
                }
            }
            .searchable(text: $query, prompt: "Buscar alimento")
            .navigationTitle("Agregar")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
    }
}

struct PortionForm: View {
    let item: FoodItem
    let onAdd: (FoodLogEntry) -> Void
    @State private var portion: Portion
    @State private var quantity: Double = 1

    init(item: FoodItem, onAdd: @escaping (FoodLogEntry) -> Void) {
        self.item = item
        self.onAdd = onAdd
        _portion = State(initialValue: item.defaultPortion)
    }

    var body: some View {
        let e = FoodLogEntry(item: item, portion: portion, quantity: quantity)
        Form {
            Picker("Porción", selection: $portion) {
                ForEach(item.portions + (item.portions.contains(.gram) ? [] : [Portion.gram]), id: \.self) { p in
                    Text(p == .gram ? "gramos" : "\(p.name) (\(Int(p.grams)) g)").tag(p)
                }
            }
            .onChange(of: portion) { _, p in quantity = p == .gram ? 100 : 1 }
            Stepper("Cantidad: \(e.servingText)", value: $quantity, in: (portion == .gram ? 10 : 0.5)...2000, step: portion == .gram ? 10 : 0.5)
            LabeledContent("Calorías", value: "\(Int(e.nutrients.kcal)) kcal")
            LabeledContent("Proteína", value: "\(Int(e.nutrients.protein)) g")
            Button("Agregar") { onAdd(e) }.bold()
        }
        .navigationTitle(item.name)
    }
}

/// "¿Qué como?": meals sized to what is still missing today, calculated on the phone.
struct SuggestionsSection: View {
    @EnvironmentObject var store: AppStore
    @State private var showAll = false

    var body: some View {
        let left = store.remainingToday
        let ideas = store.mealSuggestions
        if left.kcal >= 120, !ideas.isEmpty {
            Section {
                ForEach(showAll ? ideas : Array(ideas.prefix(3))) { s in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.idea.name).font(.subheadline.bold())
                                Text(s.summary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Me lo comí") { Task { await store.log(s.items) } }
                                .buttonStyle(.bordered).tint(Palette.food).font(.caption)
                        }
                        Text(s.nutrients.macroLine).font(.caption.monospacedDigit()).foregroundStyle(Palette.food)
                        Text("\(s.portionText.capitalized). \(s.coverText).").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                if ideas.count > 3 {
                    Button(showAll ? "Ver menos" : "Ver \(ideas.count - 3) ideas más") { showAll.toggle() }
                }
            } header: {
                Text("¿Qué como? Te faltan \(Int(left.kcal).grouped) kcal y \(Int(left.protein)) g de proteína")
            } footer: {
                Text("Se calcula solo, sin internet, con lo que llevas registrado hoy. No sugiere lo que no te gusta (Perfil).")
            }
        }
    }
}
