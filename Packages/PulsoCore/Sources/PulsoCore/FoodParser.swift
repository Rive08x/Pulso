import Foundation

/// One food understood from dictated or typed text ("dos tacos de pastor y una coca").
public struct ParsedFood: Sendable, Identifiable {
    public let id = UUID()
    public let text: String
    public var item: FoodItem
    public var portion: Portion
    public var quantity: Double
    public let alternatives: [FoodItem]

    public var grams: Double { portion.grams * quantity }
    public var nutrients: Nutrients { item.nutrients(grams: grams) }

    public func entry(date: Date = Date()) -> FoodLogEntry {
        FoodLogEntry(item: item, portion: portion, quantity: quantity, date: date)
    }

    /// Picks another food from the alternatives, keeping the amount when it makes sense.
    public mutating func choose(_ other: FoodItem) {
        if portion != .gram, let same = other.portions.first(where: { $0.name == portion.name }) {
            portion = same
        } else if portion != .gram {
            portion = other.defaultPortion
        }
        item = other
    }
}

public enum FoodParser {
    static let numberWords: [String: Double] = [
        "un": 1, "uno": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7,
        "ocho": 8, "nueve": 9, "diez": 10, "once": 11, "doce": 12, "quince": 15, "veinte": 20,
        "medio": 0.5, "media": 0.5, "cuarto": 0.25, "docena": 12, "par": 2, "unos": 1, "unas": 1,
    ]

    /// unit word → grams when the food has no portion with that name. nil = "use the food's default portion".
    static let units: [String: Double?] = [
        "g": 1, "gr": 1, "gramo": 1, "grs": 1, "kg": 1000, "kilo": 1000, "ml": 1, "mililitro": 1,
        "l": 1000, "litro": 1000, "taza": 240, "vaso": 250, "plato": 300, "tazon": 350, "cucharada": 15,
        "cucharadita": 5, "lata": 355, "botella": 600, "punado": 30, "puno": 30, "scoop": 30, "medida": 30,
        "caballito": 45, "caguama": 940, "copa": 150, "bola": 70, "rollo": 240, "orden": nil, "porcion": nil,
        "pieza": nil, "rebanada": nil, "bolsa": nil, "barra": nil, "pz": nil,
    ]
    static let gramUnits: Set<String> = ["g", "gr", "gramo", "grs", "kg", "kilo", "ml", "mililitro", "l", "litro"]

    public static func parse(_ text: String, db: FoodDatabase = .shared) -> [ParsedFood] {
        parseDetailed(text, db: db).found
    }

    /// Splits "dos tacos de pastor y una coca" into foods, and says which pieces it couldn't find.
    public static func parseDetailed(_ text: String, db: FoodDatabase = .shared) -> (found: [ParsedFood], missing: [String]) {
        // Siri and dictation bring the verb along: "registra…", "me comí…".
        let cleaned = text.replacingOccurrences(
            of: #"(?i)^\s*(oye siri,?\s*)?((me\s+)?(registra|anota|apunta|agrega|comí|comi|tomé|tome|eché|eche|desayuné|desayune|cené|cene|almorcé|almorce)\s+)+"#,
            with: "", options: .regularExpression)
        let marked = cleaned.replacingOccurrences(of: #"(?i)\s+(y|mas|más|con\s+un|con\s+una)\s+|[,;+\n]"#,
                                                  with: "|", options: .regularExpression)
        var found: [ParsedFood] = []
        var missing: [String] = []
        for piece in marked.split(separator: "|") {
            let chunk = String(piece).trimmingCharacters(in: .whitespaces)
            guard !chunk.isEmpty else { continue }
            if let p = parseChunk(chunk, db: db) { found.append(p) } else { missing.append(chunk) }
        }
        return (found, missing)
    }

    static func parseChunk(_ chunk: String, db: FoodDatabase) -> ParsedFood? {
        var words = Text.fold(chunk).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return nil }

        // Quantity
        var qty: Double?
        if let w = words.first {
            if let v = Double(w) { qty = v; words.removeFirst() }
            else if w.contains("/"), case let p = w.split(separator: "/"), p.count == 2,
                    let a = Double(p[0]), let b = Double(p[1]), b != 0 { qty = a / b; words.removeFirst() }
            else if let v = numberWords[w] {
                qty = v
                words.removeFirst()
                // "un par de", "una docena de", "un cuarto de", "kilo y medio"
                if let next = words.first, let v2 = numberWords[next], v2 >= 2 || v2 < 1 { qty = v2; words.removeFirst() }
            }
        }
        if words.first == "de" { words.removeFirst() }

        // Unit
        var unit: String?
        if let w = words.first {
            let s = Text.singular(w)
            if units.keys.contains(s) { unit = s; words.removeFirst() }
            else if units.keys.contains(w) { unit = w; words.removeFirst() }
        }
        if words.first == "medio" || words.first == "media" { qty = (qty ?? 1) + 0.5; words.removeFirst() }
        if words.first == "de" { words.removeFirst() }

        let query = words.joined(separator: " ")
        let results = db.search(query, limit: 15)
        guard let item = results.first else { return nil }

        var quantity = qty ?? 1
        var portion = item.defaultPortion
        if let u = unit {
            if gramUnits.contains(u) {
                portion = .gram
                quantity *= (units[u] ?? 1) ?? 1
            } else if let named = item.portions.first(where: { Text.singular(Text.fold($0.name)) == u }) {
                portion = named
            } else if u == "orden" {
                portion = Portion(name: "orden", grams: item.defaultPortion.grams * 4)
            } else if let g = units[u] ?? nil {
                portion = Portion(name: u, grams: g)
            }
        }
        return ParsedFood(text: chunk.trimmingCharacters(in: .whitespaces), item: item, portion: portion,
                          quantity: quantity, alternatives: Array(results.dropFirst()))
    }
}
