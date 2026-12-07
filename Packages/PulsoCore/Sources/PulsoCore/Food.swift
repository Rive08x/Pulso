import Foundation

public struct Nutrients: Codable, Sendable, Hashable {
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double

    public init(kcal: Double, protein: Double, carbs: Double, fat: Double) {
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }

    public static let zero = Nutrients(kcal: 0, protein: 0, carbs: 0, fat: 0)

    /// "264 kcal · 11 P · 34 C · 10 G" (proteína, carbohidratos, grasa en gramos)
    public var macroLine: String {
        "\(Int(kcal.rounded())) kcal · \(Int(protein.rounded())) P · \(Int(carbs.rounded())) C · \(Int(fat.rounded())) G"
    }

    public func minus(_ o: Nutrients) -> Nutrients {
        Nutrients(kcal: max(0, kcal - o.kcal), protein: max(0, protein - o.protein), carbs: max(0, carbs - o.carbs), fat: max(0, fat - o.fat))
    }

    public static func + (a: Nutrients, b: Nutrients) -> Nutrients {
        Nutrients(kcal: a.kcal + b.kcal, protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat)
    }

    public static func * (a: Nutrients, k: Double) -> Nutrients {
        Nutrients(kcal: a.kcal * k, protein: a.protein * k, carbs: a.carbs * k, fat: a.fat * k)
    }
}

public struct Portion: Codable, Sendable, Hashable {
    public let name: String
    public let grams: Double
    public init(name: String, grams: Double) {
        self.name = name
        self.grams = grams
    }
    public static let gram = Portion(name: "g", grams: 1)
}

public struct FoodItem: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let name: String
    public let aliases: [String]
    public let category: String
    /// Per 100 g (or 100 ml for drinks).
    public let per100: Nutrients
    /// First one is the default serving.
    public let portions: [Portion]

    public init(id: String, name: String, aliases: [String], category: String, per100: Nutrients, portions: [Portion]) {
        self.id = id
        self.name = name
        self.aliases = aliases
        self.category = category
        self.per100 = per100
        self.portions = portions.isEmpty ? [Portion(name: "porción", grams: 100)] : portions
    }

    public var defaultPortion: Portion { portions[0] }

    /// "264 kcal · 11 P · 34 C · 10 G" for one default serving.
    public var macroLine: String { nutrients(grams: defaultPortion.grams).macroLine }

    public func nutrients(grams: Double) -> Nutrients { per100 * (grams / 100) }

    public static func == (a: FoodItem, b: FoodItem) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

// MARK: - Text helpers (Spanish)

enum Text {
    static let stopwords: Set<String> = ["de", "con", "la", "el", "los", "las", "un", "una", "unos", "unas",
                                          "en", "al", "del", "mi", "para", "a", "me", "comi", "tome", "y", "sin"]

    static func fold(_ s: String) -> String {
        let f = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_MX"))
        let kept = f.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "/" || $0 == "." ? Character($0) : " " }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    static func singular(_ w: String) -> String {
        guard w.count > 3 else { return w }
        if w.hasSuffix("es") {
            let stem = String(w.dropLast(2))
            if let last = stem.last, "lnrdszj".contains(last) { return stem }
        }
        if w.hasSuffix("s") { return String(w.dropLast()) }
        return w
    }

    static func tokens(_ s: String, dropStopwords: Bool = true) -> [String] {
        fold(s).split(separator: " ").map(String.init)
            .filter { !dropStopwords || !stopwords.contains($0) }
            .map(singular)
    }

    static func editDistanceAtMostOne(_ a: String, _ b: String) -> Bool {
        let x = Array(a), y = Array(b)
        if abs(x.count - y.count) > 1 { return false }
        var i = 0, j = 0, edits = 0
        while i < x.count && j < y.count {
            if x[i] == y[j] { i += 1; j += 1; continue }
            edits += 1
            if edits > 1 { return false }
            if x.count > y.count { i += 1 } else if y.count > x.count { j += 1 } else { i += 1; j += 1 }
        }
        return edits + (x.count - i) + (y.count - j) <= 1
    }
}

// MARK: - Database

public final class FoodDatabase: @unchecked Sendable {
    public let items: [FoodItem]
    private let keys: [[Set<String>]]
    private let byId: [String: FoodItem]

    public init(items: [FoodItem]) {
        self.items = items
        keys = items.map { item in ([item.name] + item.aliases).map { Set(Text.tokens($0)) } }
        byId = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    public static let shared: FoodDatabase = {
        guard let url = Bundle.module.url(forResource: "foods", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let items = try? decode(data) else { return FoodDatabase(items: []) }
        return FoodDatabase(items: items)
    }()

    /// Compact JSON: {"n":name,"a":[aliases],"c":category,"k":kcal,"p":protein,"cb":carbs,"f":fat,"u":"taco:85|orden:340"}
    public static func decode(_ data: Data) throws -> [FoodItem] {
        struct Raw: Decodable {
            let n: String
            let a: [String]?
            let c: String
            let k: Double
            let p: Double
            let cb: Double
            let f: Double
            let u: String?
        }
        return try JSONDecoder().decode([Raw].self, from: data).map { r in
            let portions: [Portion] = (r.u ?? "").split(separator: "|").compactMap { part in
                let kv = part.split(separator: ":")
                guard kv.count == 2, let g = Double(kv[1]) else { return nil }
                return Portion(name: String(kv[0]), grams: g)
            }
            let id = Text.fold(r.n).replacingOccurrences(of: " ", with: "-")
            return FoodItem(id: id, name: r.n, aliases: r.a ?? [], category: r.c,
                            per100: Nutrients(kcal: r.k, protein: r.p, carbs: r.cb, fat: r.f), portions: portions)
        }
    }

    public func item(id: String) -> FoodItem? { byId[id] }

    public var categories: [String] {
        var seen = Set<String>()
        return items.map(\.category).filter { seen.insert($0).inserted }
    }

    public func items(in category: String) -> [FoodItem] { items.filter { $0.category == category } }

    /// Every food that matches, best first. Loose on purpose: any word, a prefix, a piece of a word or a typo counts.
    public func search(_ query: String, limit: Int = 60) -> [FoodItem] {
        let q = Text.tokens(query)
        guard !q.isEmpty else { return [] }
        var scored: [(FoodItem, Double)] = []
        for (idx, item) in items.enumerated() {
            var best = 0.0
            for k in keys[idx] where !k.isEmpty {
                var hits = 0.0
                for t in q {
                    if k.contains(t) { hits += 1 }
                    else if k.contains(where: { ($0.count >= 3 && t.count >= 3 && ($0.hasPrefix(t) || t.hasPrefix($0))) }) { hits += 0.8 }
                    else if t.count >= 5, k.contains(where: { Text.editDistanceAtMostOne($0, t) }) { hits += 0.7 }
                    else if t.count >= 3, k.contains(where: { $0.contains(t) }) { hits += 0.5 }
                }
                guard hits > 0 else { continue }
                var s = 2 * hits / Double(q.count) + hits / Double(k.count)
                if hits == Double(q.count) && Double(k.count) == hits { s += 3 }
                best = max(best, s)
            }
            if best > 0 { scored.append((item, best)) }
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }
}

// MARK: - Logging

public struct FoodLogEntry: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID
    public var date: Date
    public var foodId: String?
    public var name: String
    public var portionName: String
    public var quantity: Double
    public var grams: Double
    public var nutrients: Nutrients

    public init(id: UUID = UUID(), date: Date = Date(), foodId: String?, name: String, portionName: String,
                quantity: Double, grams: Double, nutrients: Nutrients) {
        self.id = id
        self.date = date
        self.foodId = foodId
        self.name = name
        self.portionName = portionName
        self.quantity = quantity
        self.grams = grams
        self.nutrients = nutrients
    }

    public init(item: FoodItem, portion: Portion, quantity: Double, date: Date = Date()) {
        let g = portion.grams * quantity
        self.init(date: date, foodId: item.id, name: item.name, portionName: portion.name,
                  quantity: quantity, grams: g, nutrients: item.nutrients(grams: g))
    }

    /// "2 taco", "150 g", "½ taza"
    public var servingText: String {
        if portionName == "g" { return "\(Int(grams.rounded())) g" }
        let q: String
        switch quantity {
        case 0.25: q = "¼"
        case 0.5: q = "½"
        case 1.5: q = "1½"
        default: q = quantity == quantity.rounded() ? "\(Int(quantity))" : String(format: "%.1f", quantity)
        }
        return "\(q) \(portionName)"
    }

    public func scaled(to newQuantity: Double) -> FoodLogEntry {
        var e = self
        let k = quantity > 0 ? newQuantity / quantity : 1
        e.quantity = newQuantity
        e.grams = grams * k
        e.nutrients = nutrients * k
        e.id = UUID()
        e.date = Date()
        return e
    }

    var groupKey: String { "\(foodId ?? name)|\(portionName)|\(quantity)" }
}

/// A saved combo, e.g. "Mi desayuno" = 3 huevos + 2 tortillas + café.
public struct MealPreset: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID
    public var name: String
    public var items: [FoodLogEntry]

    public init(id: UUID = UUID(), name: String, items: [FoodLogEntry]) {
        self.id = id
        self.name = name
        self.items = items
    }

    public var nutrients: Nutrients { items.reduce(.zero) { $0 + $1.nutrients } }
}

// MARK: - Suggestions

public enum FoodSuggestions {
    /// Ranks past entries by how often and how recently they were eaten near this time of day.
    public static func rank(history: [FoodLogEntry], now: Date = Date(), calendar: Calendar = .current, limit: Int = 6) -> [FoodLogEntry] {
        func hour(_ d: Date) -> Double {
            let c = calendar.dateComponents([.hour, .minute], from: d)
            return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
        }
        let h = hour(now)
        var score: [String: Double] = [:]
        var latest: [String: FoodLogEntry] = [:]
        for e in history where e.date <= now {
            let age = now.timeIntervalSince(e.date) / 86_400
            var dh = abs(hour(e.date) - h)
            dh = min(dh, 24 - dh)
            let s = exp(-age / 21) * (0.25 + exp(-(dh * dh) / (2 * 1.5 * 1.5)))
            score[e.groupKey, default: 0] += s
            if (latest[e.groupKey]?.date ?? .distantPast) < e.date { latest[e.groupKey] = e }
        }
        return score.sorted { $0.value > $1.value }.prefix(limit).compactMap { latest[$0.key] }
    }

    /// Starter picks before there is any history.
    public static func defaults(hour: Int, db: FoodDatabase = .shared) -> [FoodLogEntry] {
        let names: [String]
        switch hour {
        case 5..<11: names = ["Huevo", "Avena", "Café con leche", "Plátano", "Proteína whey", "Pan integral"]
        case 11..<17: names = ["Pechuga de pollo asada", "Arroz blanco", "Tortilla de maíz", "Frijoles de la olla", "Proteína whey", "Aguacate"]
        default: names = ["Quesadilla de maíz", "Taco al pastor", "Yogur griego natural", "Proteína whey", "Pan integral", "Plátano"]
        }
        return names.compactMap { n in db.items.first { $0.name == n } }
            .map { FoodLogEntry(item: $0, portion: $0.defaultPortion, quantity: 1) }
    }
}
