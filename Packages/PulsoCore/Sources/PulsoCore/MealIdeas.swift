import Foundation

public enum MealKind: String, Codable, Sendable, CaseIterable {
    case desayuno, comida, cena, colacion

    public var label: String {
        switch self {
        case .desayuno: return "Desayuno"
        case .comida: return "Comida"
        case .cena: return "Cena"
        case .colacion: return "Colación"
        }
    }
}

/// A ready-made meal built from the food database.
public struct MealIdea: Sendable, Identifiable, Hashable {
    public var id: String { name }
    public let name: String
    public let kind: MealKind
    public let items: [FoodLogEntry]

    public init(name: String, kind: MealKind, items: [FoodLogEntry]) {
        self.name = name
        self.kind = kind
        self.items = items
    }

    public var nutrients: Nutrients { items.reduce(.zero) { $0 + $1.nutrients } }
}

/// A meal idea sized to what is still missing today.
public struct MealSuggestion: Sendable, Identifiable {
    public var id: String { idea.name }
    public let idea: MealIdea
    /// Portion multiplier applied to the whole meal (0.5 … 2).
    public let scale: Double
    public let items: [FoodLogEntry]
    public let nutrients: Nutrients
    /// Share of the day's missing calories / protein this meal covers (0…1+).
    public let kcalCover: Double
    public let proteinCover: Double
    let score: Double

    public var portionText: String {
        switch scale {
        case 0.5: return "media porción"
        case 0.75: return "¾ de porción"
        case 1: return "porción normal"
        case 1.25: return "porción y cuarto"
        case 1.5: return "porción y media"
        default: return "porción doble"
        }
    }

    /// "Cubre 62 % de las kcal y 80 % de la proteína que te faltan"
    public var coverText: String {
        "Cubre \(Int((min(kcalCover, 1) * 100).rounded())) % de las kcal y \(Int((min(proteinCover, 1) * 100).rounded())) % de la proteína que te faltan"
    }

    public var summary: String {
        items.map { $0.quantity == 1 && $0.portionName != "g" ? $0.name : "\($0.servingText) \($0.name)" }.joined(separator: ", ")
    }
}

/// Offline meal suggestions: everything is computed on the device from the bundled food table.
public enum MealIdeas {
    static let lactose: Set<String> = ["Queso panela", "Queso fresco", "Crema", "Yogur natural", "Yogur bebible", "Helado", "Flan",
                                       "Queso cottage", "Queso amarillo", "Espagueti blanco", "Crema Knorr", "Malteada", "Paleta de crema"]

    static func idea(_ name: String, _ kind: MealKind, _ spec: [(String, String?, Double)], db: FoodDatabase) -> MealIdea? {
        let items = spec.map { PlanDefaults.entry($0.0, $0.1, $0.2, db: db) }
        guard !items.contains(where: { $0 == nil }) else { return nil }
        return MealIdea(name: name, kind: kind, items: items.compactMap { $0 })
    }

    /// About 45 everyday Mexican meals, from light snacks to full plates.
    public static func library(db: FoodDatabase = .shared) -> [MealIdea] {
        let specs: [(String, MealKind, [(String, String?, Double)])] = [
            // Comidas
            ("Pollo con arroz y frijoles", .comida, [("Pechuga de pollo asada", "g", 150), ("Arroz blanco", "taza", 1), ("Frijoles de la olla", "taza", 1), ("Tortilla de maíz", nil, 3), ("Aguacate", "medio", 1)]),
            ("Bistec con arroz y frijoles", .comida, [("Bistec de res", "g", 180), ("Arroz blanco", "taza", 1), ("Frijoles de la olla", "porción", 1), ("Tortilla de maíz", nil, 3)]),
            ("Carne asada con guacamole", .comida, [("Carne asada", "g", 200), ("Guacamole", nil, 1), ("Frijoles refritos", nil, 1), ("Tortilla de maíz", nil, 4)]),
            ("Sopa Knorr con pollo y tortillas", .comida, [("Sopa Knorr de fideo", nil, 1), ("Pechuga de pollo asada", "g", 150), ("Tortilla de maíz", nil, 3), ("Aguacate", "medio", 1)]),
            ("Caldo de pollo con arroz", .comida, [("Caldo de pollo", nil, 1), ("Arroz blanco", "taza", 1), ("Tortilla de maíz", nil, 3), ("Aguacate", "medio", 1)]),
            ("Milanesa de pollo con arroz", .comida, [("Milanesa de pollo", nil, 1), ("Arroz rojo", "taza", 1), ("Frijoles refritos", nil, 1), ("Tortilla de maíz", nil, 2)]),
            ("Picadillo con arroz", .comida, [("Picadillo", nil, 2), ("Arroz blanco", "taza", 1), ("Tortilla de maíz", nil, 3)]),
            ("Pollo en salsa verde con arroz", .comida, [("Pollo en salsa verde", nil, 1), ("Arroz blanco", "taza", 1), ("Frijoles de la olla", "porción", 1), ("Tortilla de maíz", nil, 3)]),
            ("Carne en su jugo con frijoles", .comida, [("Carne en su jugo", nil, 1), ("Frijoles de la olla", "taza", 1), ("Tortilla de maíz", nil, 4)]),
            ("Enchiladas verdes con frijoles", .comida, [("Enchiladas verdes", nil, 1), ("Frijoles refritos", nil, 1)]),
            ("Mole con pollo y arroz", .comida, [("Mole con pollo", nil, 1), ("Arroz rojo", "taza", 1), ("Tortilla de maíz", nil, 2)]),
            ("Espagueti a la boloñesa", .comida, [("Spaghetti a la boloñesa", nil, 1), ("Pan blanco", nil, 2)]),
            ("Arroz con pollo", .comida, [("Arroz con pollo", nil, 1), ("Tortilla de maíz", nil, 2), ("Aguacate", "medio", 1)]),
            ("Fajitas de res con tortillas", .comida, [("Fajitas de res", nil, 1), ("Arroz rojo", "taza", 1), ("Tortilla de harina", nil, 3)]),
            ("Alambre con tortillas", .comida, [("Alambre", nil, 1), ("Tortilla de maíz", nil, 4)]),
            ("Pozole con tostadas", .comida, [("Pozole rojo", nil, 1), ("Tostada", nil, 3), ("Aguacate", "medio", 1)]),
            ("Torta de milanesa", .comida, [("Torta de milanesa", nil, 1)]),
            ("Lonche de pierna", .comida, [("Lonche de pierna", nil, 1)]),
            ("Burrito de carne con frijoles", .comida, [("Burrito de carne", nil, 1), ("Frijoles refritos", nil, 1)]),
            ("Tacos de bistec", .comida, [("Taco de bistec", nil, 4)]),
            ("Tacos al pastor", .comida, [("Taco al pastor", nil, 5)]),
            ("Tacos de birria", .comida, [("Taco de birria", nil, 4)]),
            ("Hamburguesa con papas", .comida, [("Hamburguesa con queso", nil, 1), ("Papas a la francesa", "orden", 1)]),
            // Cenas
            ("Quesadillas", .cena, [("Quesadilla de maíz", nil, 3)]),
            ("Huevo con chilaquiles", .cena, [("Chilaquiles con huevo", "plato", 1)]),
            ("Huevos con jamón y frijoles", .cena, [("Huevos con jamón", nil, 1), ("Frijoles refritos", nil, 1), ("Tortilla de maíz", nil, 3)]),
            ("Huevos a la mexicana con tortillas", .cena, [("Huevos a la mexicana", nil, 1), ("Frijoles de la olla", "porción", 1), ("Tortilla de maíz", nil, 3)]),
            ("Molletes", .cena, [("Molletes", nil, 3)]),
            ("Sincronizadas", .cena, [("Sincronizada", nil, 2)]),
            ("Tacos de pollo", .cena, [("Taco de pollo", nil, 4)]),
            ("Tacos de asada", .cena, [("Taco de asada", nil, 4)]),
            ("Tostadas de tinga", .cena, [("Tostada de tinga", nil, 3)]),
            ("Pasta con pollo", .cena, [("Pasta cocida", "plato", 1), ("Pechuga de pollo asada", "g", 120), ("Aceite", "cucharada", 1)]),
            ("Sándwiches de pollo con leche", .cena, [("Sándwich de pollo", nil, 2), ("Leche entera", nil, 1)]),
            ("Hot cakes con huevo", .cena, [("Hot cakes", nil, 3), ("Huevo", nil, 2), ("Miel", nil, 1)]),
            ("Avena con plátano y cacahuate", .cena, [("Avena", "taza", 1), ("Leche entera", nil, 1), ("Plátano", nil, 1), ("Crema de cacahuate", nil, 2)]),
            ("Tamales con atole", .cena, [("Tamal verde", nil, 2), ("Atole", nil, 1)]),
            ("Gringas", .cena, [("Gringa", nil, 2)]),
            ("Pizza", .cena, [("Pizza de pepperoni", nil, 3)]),
            ("Sopa Knorr con huevos y tortillas", .cena, [("Sopa Knorr de fideo", nil, 1), ("Huevo", nil, 3), ("Tortilla de maíz", nil, 3)]),
            // Desayunos
            ("Licuado Bestia", .desayuno, [("Licuado Bestia", nil, 1)]),
            ("Chilaquiles con pollo", .desayuno, [("Chilaquiles con pollo", nil, 1), ("Frijoles refritos", nil, 1)]),
            ("Huevos con chorizo y tortillas", .desayuno, [("Huevos con chorizo", nil, 1), ("Tortilla de maíz", nil, 3), ("Frijoles refritos", nil, 1)]),
            ("Omelette con pan", .desayuno, [("Omelette de jamón y queso", nil, 1), ("Pan integral", nil, 2), ("Jugo de naranja", nil, 1)]),
            // Colaciones
            ("Leche con crema de cacahuate", .colacion, [("Leche entera", nil, 1), ("Crema de cacahuate", nil, 2)]),
            ("Yogur griego con granola y plátano", .colacion, [("Yogur griego natural", nil, 1), ("Granola", nil, 1), ("Plátano", nil, 1)]),
            ("Barrita y plátano", .colacion, [("Barra de proteína", nil, 1), ("Plátano", nil, 1)]),
            ("Cacahuates con Lala", .colacion, [("Cacahuates", "g", 60), ("Lechita Lala de proteína", nil, 1)]),
            ("Pan con crema de cacahuate y leche", .colacion, [("Pan con crema de cacahuate", nil, 2), ("Leche entera", nil, 1)]),
            ("Proteína con plátano y avena", .colacion, [("Proteína whey", nil, 1), ("Plátano", nil, 1), ("Avena", "porción", 1)]),
            ("Huevos cocidos con tortillas", .colacion, [("Huevo", nil, 3), ("Tortilla de maíz", nil, 2)]),
            ("Plátano con pan y miel", .colacion, [("Plátano", nil, 1), ("Pan con miel", nil, 2)]),
        ]
        return specs.compactMap { idea($0.0, $0.1, $0.2, db: db) }
    }

    static func allowed(_ idea: MealIdea, dislikes: [String], lactoseFree: Bool) -> Bool {
        let names = ([idea.name] + idea.items.map(\.name)).map { Text.fold($0) }
        for d in dislikes.map({ Text.fold($0) }) where !d.isEmpty {
            if names.contains(where: { $0.contains(d) }) { return false }
        }
        if lactoseFree, idea.items.contains(where: { lactose.contains($0.name) }) { return false }
        return true
    }

    /// Which kinds of meal make sense at this hour.
    static func kinds(hour: Int) -> Set<MealKind> {
        switch hour {
        case ..<11: return [.desayuno, .colacion]
        case ..<17: return [.comida, .colacion]
        default: return [.cena, .colacion, .comida]
        }
    }

    /// Ranks meals by how well they fill what is still missing today.
    /// - Parameters:
    ///   - remaining: what is left of today's targets.
    ///   - mealsLeft: meals still to come today (the suggestion aims at one meal's share).
    public static func suggest(remaining: Nutrients, mealsLeft: Int, hour: Int, dislikes: [String] = [], lactoseFree: Bool = false,
                               extra: [MealIdea] = [], db: FoodDatabase = .shared, limit: Int = 8) -> [MealSuggestion] {
        guard remaining.kcal >= 120 else { return [] }
        let share = 1 / Double(max(1, mealsLeft))
        // Aim at this meal's share, but never a snack-sized target for a real meal nor an impossible plate.
        let target = Nutrients(kcal: Stats.clamp(remaining.kcal * share, min(remaining.kcal, 250), 1500),
                               protein: remaining.protein * share, carbs: remaining.carbs * share, fat: remaining.fat * share)
        let wanted = kinds(hour: hour)
        var out: [MealSuggestion] = []
        for idea in library(db: db) + extra where allowed(idea, dislikes: dislikes, lactoseFree: lactoseFree) {
            let n = idea.nutrients
            guard n.kcal > 0 else { continue }
            var best: (Double, Double)?
            for s in [0.5, 0.75, 1, 1.25, 1.5, 2.0] {
                let kErr = abs(n.kcal * s - target.kcal) / max(target.kcal, 1)
                let pShort = max(0, target.protein - n.protein * s) / max(target.protein, 10)
                let fOver = max(0, n.fat * s - target.fat * 1.3) / max(target.fat, 10)
                var err = kErr + 0.9 * pShort + 0.25 * fOver + (s == 1 ? 0 : 0.04)
                if !wanted.contains(idea.kind) { err += 0.6 }
                if idea.kind == .colacion && target.kcal > 600 { err += 0.3 }
                if best == nil || err < best!.1 { best = (s, err) }
            }
            guard let (scale, err) = best else { continue }
            let items = idea.items.map { e -> FoodLogEntry in
                var c = e.scaled(to: e.portionName == "g" ? (e.quantity * scale / 10).rounded() * 10 : e.quantity * scale)
                c.id = UUID()
                return c
            }
            let total = items.reduce(Nutrients.zero) { $0 + $1.nutrients }
            out.append(MealSuggestion(idea: idea, scale: scale, items: items, nutrients: total,
                                      kcalCover: total.kcal / max(remaining.kcal, 1),
                                      proteinCover: remaining.protein > 5 ? total.protein / remaining.protein : 1, score: err))
        }
        return Array(out.sorted { $0.score < $1.score }.prefix(limit))
    }
}
