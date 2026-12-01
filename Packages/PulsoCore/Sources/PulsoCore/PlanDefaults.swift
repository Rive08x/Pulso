import Foundation

/// Álvaro's school-day plan as one-tap combos (plan v2, 27 nov 2026, all lactose-free).
public enum PlanDefaults {
    static func entry(_ name: String, _ portion: String? = nil, _ qty: Double, db: FoodDatabase) -> FoodLogEntry? {
        guard let item = db.items.first(where: { $0.name == name }) else { return nil }
        let p: Portion
        if portion == "g" { p = .gram }
        else { p = item.portions.first { $0.name == portion } ?? item.defaultPortion }
        return FoodLogEntry(item: item, portion: p, quantity: qty)
    }

    public static func combos(db: FoodDatabase = .shared) -> [MealPreset] {
        func preset(_ name: String, _ items: [FoodLogEntry?]) -> MealPreset {
            MealPreset(name: name, items: items.compactMap { $0 })
        }
        return [
            preset("06:00 Licuado Bestia + creatina", [entry("Licuado Bestia", nil, 1, db: db), entry("Creatina", nil, 1, db: db)]),
            preset("09:00 Chilaquiles con huevo", [entry("Chilaquiles con huevo", nil, 1, db: db)]),
            preset("09:00 Molletes dulces", [entry("Mollete dulce", nil, 2, db: db)]),
            preset("09:00 Taquitos de barbacoa", [entry("Taco de barbacoa", nil, 3, db: db)]),
            preset("11:30 Cacahuates + Lala", [entry("Cacahuates", "g", 60, db: db), entry("Lechita Lala de proteína", nil, 1, db: db)]),
            preset("14:30 Comida completa", [entry("Bistec de res", "g", 150, db: db), entry("Arroz blanco", "taza", 1.5, db: db),
                                             entry("Frijoles de la olla", "porción", 1, db: db), entry("Tortilla de maíz", nil, 2, db: db),
                                             entry("Aguacate", "medio", 1, db: db), entry("Aceite", "cucharada", 1, db: db)]),
            preset("16:30 Pre-entreno", [entry("Plátano", nil, 1, db: db), entry("Pan con miel", nil, 2, db: db)]),
            preset("20:30 Quesadillas", [entry("Quesadilla de maíz", nil, 2, db: db), entry("Leche entera", nil, 1, db: db)]),
            preset("20:30 Pasta con atún", [entry("Pasta cocida", "plato", 1, db: db), entry("Atún en agua", nil, 1, db: db),
                                            entry("Aceite", "cucharada", 1, db: db)]),
            preset("Nivel 3: leche + crema de cacahuate", [entry("Leche entera", nil, 1, db: db), entry("Crema de cacahuate", nil, 2, db: db)]),
        ]
    }
}
