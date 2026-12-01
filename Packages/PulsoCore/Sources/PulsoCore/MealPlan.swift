import Foundation

/// School day or a day without classes (weekends, holidays).
public enum DayType: String, Codable, Sendable, CaseIterable {
    case school, free

    public var label: String { self == .school ? "Día de escuela" : "Día libre" }
}

/// One meal of the day at a fixed time, with the foods you chose.
public struct MealSlot: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID
    /// Minutes after midnight.
    public var time: Int
    public var name: String
    public var items: [FoodLogEntry]
    public var remind: Bool

    public init(id: UUID = UUID(), time: Int, name: String, items: [FoodLogEntry], remind: Bool = true) {
        self.id = id
        self.time = time
        self.name = name
        self.items = items
        self.remind = remind
    }

    public var nutrients: Nutrients { items.reduce(.zero) { $0 + $1.nutrients } }
    public var clock: String { String(format: "%d:%02d", time / 60, time % 60) }
    /// "Licuado Bestia, 2 Huevo, 1 Tortilla de maíz"
    public var summary: String { items.map { $0.quantity == 1 && $0.portionName != "g" ? $0.name : "\($0.servingText) \($0.name)" }.joined(separator: ", ") }
}

public struct MealPlan: Codable, Sendable, Hashable {
    public var slots: [MealSlot]

    public init(slots: [MealSlot]) {
        self.slots = slots.sorted { $0.time < $1.time }
    }

    public var nutrients: Nutrients { slots.reduce(.zero) { $0 + $1.nutrients } }

    /// The meal to eat now: the latest one whose time has come (or is within 45 min) and isn't logged yet.
    public func current(minutes now: Int, eatenNames: Set<String>) -> MealSlot? {
        slots.filter { $0.time <= now + 45 && !$0.items.isEmpty && !$0.items.allSatisfy { eatenNames.contains($0.name) } }
            .max { $0.time < $1.time }
    }

    public func next(after now: Int) -> MealSlot? { slots.first { $0.time > now } }
}

/// The calendar of school days: Mon–Fri are school unless marked otherwise.
public struct SchoolCalendar: Codable, Sendable, Hashable {
    /// "yyyy-MM-dd" days without classes on a weekday.
    public var noSchool: Set<String>

    public init(noSchool: Set<String> = []) { self.noSchool = noSchool }

    public static func key(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public func dayType(_ d: Date, calendar: Calendar = .current) -> DayType {
        let wd = calendar.component(.weekday, from: d)
        if wd == 1 || wd == 7 { return .free }
        return noSchool.contains(Self.key(d, calendar: calendar)) ? .free : .school
    }

    public mutating func setNoSchool(_ d: Date, _ on: Bool, calendar: Calendar = .current) {
        let k = Self.key(d, calendar: calendar)
        if on { noSchool.insert(k) } else { noSchool.remove(k) }
        // Forget days that already passed.
        let today = Self.key(Date(), calendar: calendar)
        noSchool = noSchool.filter { $0 >= today }
    }
}

extension PlanDefaults {
    static func slot(_ h: Int, _ m: Int, _ name: String, _ items: [FoodLogEntry?]) -> MealSlot {
        MealSlot(time: h * 60 + m, name: name, items: items.compactMap { $0 })
    }

    /// Mon–Fri: up at 6, molletes at 9:30, bar at 12:20, out of school at 13:40. ~3,930 kcal, ~215 g protein, lactose-free, no tuna.
    public static func schoolDay(db: FoodDatabase = .shared) -> MealPlan {
        MealPlan(slots: [
            slot(6, 0, "Licuado y desayuno", [entry("Licuado Bestia", nil, 1, db: db), entry("Creatina", nil, 1, db: db),
                                              entry("Huevo", nil, 2, db: db), entry("Tortilla de maíz", nil, 1, db: db)]),
            slot(9, 30, "Molletes", [entry("Molletes", nil, 2, db: db)]),
            slot(12, 20, "Barrita", [entry("Barra de proteína", nil, 1, db: db)]),
            slot(14, 15, "Comida", [entry("Pechuga de pollo asada", "g", 150, db: db), entry("Arroz blanco", "taza", 1, db: db),
                                    entry("Frijoles de la olla", "taza", 1, db: db), entry("Tortilla de maíz", nil, 3, db: db),
                                    entry("Aguacate", "medio", 1, db: db)]),
            slot(17, 0, "Pre-entreno", [entry("Plátano", nil, 1, db: db), entry("Pan con miel", nil, 2, db: db)]),
            slot(20, 30, "Cena", [entry("Quesadilla de maíz", nil, 2, db: db), entry("Leche entera", nil, 1, db: db)]),
        ])
    }

    /// Weekends and days without classes: wake up later, same total. ~3,935 kcal, ~215 g protein.
    public static func freeDay(db: FoodDatabase = .shared) -> MealPlan {
        MealPlan(slots: [
            slot(9, 0, "Licuado", [entry("Licuado Bestia", nil, 1, db: db), entry("Creatina", nil, 1, db: db)]),
            slot(11, 0, "Desayuno", [entry("Chilaquiles con huevo", nil, 1, db: db)]),
            slot(14, 30, "Comida", [entry("Bistec de res", "g", 180, db: db), entry("Arroz blanco", "taza", 1, db: db),
                                    entry("Frijoles de la olla", "taza", 1, db: db), entry("Tortilla de maíz", nil, 3, db: db),
                                    entry("Aguacate", "medio", 1, db: db), entry("Aceite", "cucharada", 1, db: db)]),
            slot(17, 30, "Colación", [entry("Yogur griego natural", nil, 1, db: db), entry("Granola", nil, 1, db: db),
                                      entry("Plátano", nil, 1, db: db)]),
            slot(20, 30, "Cena", [entry("Taco de bistec", nil, 4, db: db)]),
        ])
    }
}
