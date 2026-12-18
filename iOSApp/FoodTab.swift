import SwiftUI
import VisionKit
import PulsoCore

struct FoodTab: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var text = ""
    @State private var parsed: [ParsedFood] = []
    @State private var scanning = false
    @State private var scanStatus: String?
    @State private var editing: FoodItem?
    @State private var newPresetName = ""
    @State private var askPreset = false

    var body: some View {
        NavigationStack {
            List {
                if let s = store.snapshot {
                    Section {
                        MacroBar(label: "Calorías", value: s.eaten.kcal, goal: Double(s.targets.kcal), unit: "kcal")
                        MacroBar(label: "Proteína", value: s.eaten.protein, goal: Double(s.targets.protein), unit: "g")
                        MacroBar(label: "Carbohidratos", value: s.eaten.carbs, goal: Double(s.targets.carbs), unit: "g")
                        MacroBar(label: "Grasa", value: s.eaten.fat, goal: Double(s.targets.fat), unit: "g")
                        if let a = s.levelAdvice {
                            Label(a, systemImage: s.levelStep > 0 ? "arrow.up.circle.fill" : (s.levelStep < 0 ? "arrow.down.circle.fill" : "checkmark.circle.fill"))
                                .foregroundStyle(s.levelStep == 0 ? Palette.recovery : Palette.amber)
                        }
                        MacroBar(label: "Agua", value: s.waterMl / 1000, goal: s.waterGoalMl / 1000, unit: "L")
                    } footer: {
                        Text(store.state.profile.customTargets != nil
                             ? "Metas de tu plan. Pésate en ayunas 3 veces por semana y Pulso te dice si subir o bajar de nivel. Todo sin lactosa: leche deslactosada entera."
                             : "La meta se ajusta sola cada semana según cómo cambia tu peso.")
                    }
                }

                Section {
                    Label("Dile a Siri: «Anota comida en Pulso»", systemImage: "waveform")
                    Text("Te pregunta qué comiste y lo anota. También: «Ya comí en Pulso», «Anota agua en Pulso», «Cuánto me falta en Pulso».")
                        .font(.caption).foregroundStyle(.secondary)
                    if !store.state.unknownFoods.isEmpty {
                        NavigationLink("Alimentos por agregar (\(store.state.unknownFoods.count))") { WeeklyReportView() }
                    }
                }
                MealPlanSection()
                SuggestionsSection()

                Section("Escribe o dicta lo que comiste") {
                    TextField("Ej. 3 huevos, 2 tortillas y un café con leche", text: $text, axis: .vertical)
                        .onSubmit { parsed = FoodParser.parse(text, db: store.foodDatabase) }
                    if !parsed.isEmpty {
                        ForEach($parsed) { $p in
                            HStack {
                                VStack(alignment: .leading) {
                                    Picker(p.item.name, selection: Binding(get: { p.item }, set: { $p.wrappedValue.choose($0) })) {
                                        ForEach([p.item] + p.alternatives) { Text($0.name).tag($0) }
                                    }
                                    .pickerStyle(.menu)
                                    Text(p.entry().servingText).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Stepper("", value: $p.quantity, in: 0.5...50, step: p.portion == .gram ? 10 : 0.5).labelsHidden()
                                Text("\(Int(p.nutrients.kcal))").monospacedDigit().foregroundStyle(Palette.food)
                            }
                        }
                        Button("Guardar \(parsed.count) alimento(s)") {
                            let entries = parsed.map { $0.entry() }
                            Task { await store.log(entries) }
                            parsed = []
                            text = ""
                        }
                    }
                }

                Section {
                    Button { scanning = true } label: { Label("Escanear código de barras", systemImage: "barcode.viewfinder") }
                        .disabled(!DataScannerViewController.isSupported)
                    if let s = scanStatus { Text(s).font(.footnote) }
                    TextField("Buscar en el menú (\(store.foodDatabase.items.count) alimentos)", text: $query)
                    if !query.isEmpty {
                        let results = store.foodDatabase.search(query)
                        Text("\(results.count) resultados · P = proteína, C = carbohidratos, G = grasa").font(.caption2).foregroundStyle(.secondary)
                        ForEach(results) { item in
                            Button { editing = item } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).foregroundStyle(.primary)
                                    Text("\(item.macroLine) · por \(item.defaultPortion.name) (\(Int(item.defaultPortion.grams)) g)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Section {
                    ForEach(store.todayFoods) { e in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(e.name)
                                Text(e.servingText).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(Int(e.nutrients.kcal)) kcal · \(Int(e.nutrients.protein)) P").font(.caption).monospacedDigit()
                        }
                    }
                    .onDelete { idx in
                        let items = idx.map { store.todayFoods[$0] }
                        Task { for e in items { await store.deleteFood(e) } }
                    }
                    if !store.todayFoods.isEmpty {
                        Button("Guardar lo de hoy como combo") { askPreset = true }
                    }
                } header: { Text("Hoy") }

                Section {
                    ForEach(store.state.presets) { p in
                        HStack {
                            Text(p.name)
                            Spacer()
                            Text("\(Int(p.nutrients.kcal)) kcal").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { store.state.presets.remove(atOffsets: $0) }
                } header: { Text("Combos (salen en el reloj)") }
            }
            .navigationTitle("Comida")
            .sheet(item: $editing) { item in
                PhonePortionSheet(item: item) { e in Task { await store.log([e]) } }
                    .presentationDetents([.medium])
            }
            .sheet(isPresented: $scanning) {
                BarcodeScanner { code in
                    scanning = false
                    Task { await lookup(code) }
                }
                .ignoresSafeArea()
            }
            .alert("Nombre del combo", isPresented: $askPreset) {
                TextField("Ej. Mi desayuno", text: $newPresetName)
                Button("Guardar") {
                    let name = newPresetName.isEmpty ? "Combo" : newPresetName
                    store.state.presets.append(MealPreset(name: name, items: store.todayFoods.reversed()))
                    newPresetName = ""
                }
                Button("Cancelar", role: .cancel) {}
            }
        }
    }

    func lookup(_ code: String) async {
        scanStatus = "Buscando \(code)…"
        do {
            if let item = try await OpenFoodFacts.product(code) {
                if !store.state.customFoods.contains(where: { $0.id == item.id }) { store.state.customFoods.append(item) }
                scanStatus = nil
                editing = item
            } else {
                scanStatus = "No encontré ese producto en Open Food Facts."
            }
        } catch {
            scanStatus = "Sin conexión: \(error.localizedDescription)"
        }
    }
}

struct MacroBar: View {
    let label: String
    let value: Double
    let goal: Double
    let unit: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text("\(Int(value)) / \(Int(goal)) \(unit)").monospacedDigit().foregroundStyle(.secondary)
            }
            .font(.subheadline)
            ProgressView(value: min(value, goal), total: max(goal, 1)).tint(Palette.food)
        }
    }
}

struct PhonePortionSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: FoodItem
    let onSave: (FoodLogEntry) -> Void
    @State private var portion: Portion
    @State private var quantity: Double = 1

    init(item: FoodItem, onSave: @escaping (FoodLogEntry) -> Void) {
        self.item = item
        self.onSave = onSave
        _portion = State(initialValue: item.defaultPortion)
    }

    var body: some View {
        let e = FoodLogEntry(item: item, portion: portion, quantity: quantity)
        NavigationStack {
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
                LabeledContent("Carbs · Grasa", value: "\(Int(e.nutrients.carbs)) g · \(Int(e.nutrients.fat)) g")
            }
            .navigationTitle(item.name)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { onSave(e); dismiss() }
                }
            }
        }
    }
}

/// Packaged foods by barcode. Only the barcode leaves the phone.
enum OpenFoodFacts {
    struct Response: Decodable {
        let status: Int?
        let product: Product?
    }
    struct Product: Decodable {
        let product_name: String?
        let serving_quantity: Double?
        let nutriments: [String: Double]?

        enum CodingKeys: String, CodingKey { case product_name, serving_quantity, nutriments }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            product_name = try? c.decode(String.self, forKey: .product_name)
            serving_quantity = (try? c.decode(Double.self, forKey: .serving_quantity))
                ?? (try? c.decode(String.self, forKey: .serving_quantity)).flatMap(Double.init)
            // nutriments mixes numbers and strings; keep the numbers.
            if let raw = try? c.nestedContainer(keyedBy: AnyKey.self, forKey: .nutriments) {
                var out: [String: Double] = [:]
                for k in raw.allKeys { if let v = try? raw.decode(Double.self, forKey: k) { out[k.stringValue] = v } }
                nutriments = out
            } else {
                nutriments = nil
            }
        }
    }
    struct AnyKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    static func product(_ code: String) async throws -> FoodItem? {
        let digits = code.filter(\.isNumber)
        guard !digits.isEmpty,
              let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(digits).json?fields=product_name,serving_quantity,nutriments")
        else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Pulso/0.1 (app personal)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        let r = try JSONDecoder().decode(Response.self, from: data)
        guard let p = r.product, let n = p.nutriments, let kcal = n["energy-kcal_100g"] else { return nil }
        var portions: [Portion] = []
        if let s = p.serving_quantity, s > 0 { portions.append(Portion(name: "porción", grams: s)) }
        portions.append(.gram)
        return FoodItem(id: "off-\(digits)", name: p.product_name?.isEmpty == false ? p.product_name! : "Producto \(digits)",
                        aliases: [], category: "Mis productos",
                        per100: Nutrients(kcal: kcal, protein: n["proteins_100g"] ?? 0, carbs: n["carbohydrates_100g"] ?? 0, fat: n["fat_100g"] ?? 0),
                        portions: portions)
    }
}

struct BarcodeScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode()], qualityLevel: .balanced,
                                           isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        var done = false
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for item in addedItems {
                if case let .barcode(b) = item, let v = b.payloadStringValue {
                    done = true
                    dataScanner.stopScanning()
                    onCode(v)
                    return
                }
            }
        }
    }
}
