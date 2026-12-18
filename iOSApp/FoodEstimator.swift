import Foundation
import FoundationModels
import PulsoCore

/// A guess of one serving of a food, filled in by the on-device Apple model.
@Generable
struct FoodGuess {
    @Guide(description: "Nombre corto del alimento en español, como se dice en México")
    var name: String
    @Guide(description: "Nombre de la porción típica: pieza, plato, vaso, taco, rebanada, bolsa, lata")
    var portion: String
    @Guide(description: "Gramos (o mililitros) de esa porción")
    var grams: Double
    @Guide(description: "Kilocalorías de UNA porción")
    var kcal: Double
    @Guide(description: "Gramos de proteína de UNA porción")
    var protein: Double
    @Guide(description: "Gramos de carbohidratos de UNA porción")
    var carbs: Double
    @Guide(description: "Gramos de grasa de UNA porción")
    var fat: Double
}

/// Fills foods that aren't in the menu: first Apple's on-device model (no internet, iPhones with Apple Intelligence),
/// then Open Food Facts (packaged products, needs internet). Whatever it finds is saved as your own food.
enum FoodEstimator {
    static var aiAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    static func resolve(_ text: String) async -> FoodItem? {
        let words = text.lowercased().replacingOccurrences(of: #"^\s*(un|una|unos|unas|dos|tres|cuatro|cinco|\d+)\s+"#,
                                                           with: "", options: .regularExpression)
        if aiAvailable, let item = await estimate(words) { return item }
        return await OpenFoodFacts.search(words)
    }

    static func estimate(_ text: String) async -> FoodItem? {
        let session = LanguageModelSession(instructions: """
            Eres nutriólogo en México. Estimas valores nutricionales realistas de comida casera, de la calle, de cadenas y \
            productos empacados mexicanos. Usa porciones típicas de México.
            """)
        do {
            let r = try await session.respond(to: "Estima una porción típica de: \(text)", generating: FoodGuess.self)
            return item(from: r.content, said: text)
        } catch {
            return nil
        }
    }

    static func item(from g: FoodGuess, said: String) -> FoodItem? {
        guard g.grams >= 5, g.grams <= 2500, g.kcal >= 0, g.kcal <= 4000 else { return nil }
        var kcal = g.kcal
        let fromMacros = g.protein * 4 + g.carbs * 4 + g.fat * 9
        if fromMacros > 0, abs(fromMacros - kcal) / max(kcal, 1) > 0.35 { kcal = fromMacros }
        let k = 100 / g.grams
        let name = g.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? said : g.name
        let portion = g.portion.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return FoodItem(id: "ai-" + said.lowercased().replacingOccurrences(of: " ", with: "-"),
                        name: name.prefix(1).uppercased() + name.dropFirst(), aliases: [said],
                        category: "Mis alimentos",
                        per100: Nutrients(kcal: kcal * k, protein: g.protein * k, carbs: g.carbs * k, fat: g.fat * k),
                        portions: [Portion(name: portion.isEmpty ? "porción" : portion, grams: g.grams), .gram])
    }
}

extension OpenFoodFacts {
    /// Text search for packaged products. Only the food words are sent.
    static func search(_ text: String) async -> FoodItem? {
        var comps = URLComponents(string: "https://world.openfoodfacts.org/cgi/search.pl")!
        comps.queryItems = [.init(name: "search_terms", value: text), .init(name: "search_simple", value: "1"),
                            .init(name: "action", value: "process"), .init(name: "json", value: "1"),
                            .init(name: "page_size", value: "5"), .init(name: "fields", value: "code,product_name,serving_quantity,nutriments")]
        guard let url = comps.url else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("Pulso/0.3 (app personal)", forHTTPHeaderField: "User-Agent")
        struct Page: Decodable { let products: [Product]? }
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let page = try? JSONDecoder().decode(Page.self, from: data) else { return nil }
        for p in page.products ?? [] {
            guard let n = p.nutriments, let kcal = n["energy-kcal_100g"], let name = p.product_name, !name.isEmpty else { continue }
            var portions: [Portion] = []
            if let s = p.serving_quantity, s > 0 { portions.append(Portion(name: "porción", grams: s)) }
            portions.append(.gram)
            return FoodItem(id: "off-" + text.lowercased().replacingOccurrences(of: " ", with: "-"), name: name, aliases: [text],
                            category: "Mis alimentos",
                            per100: Nutrients(kcal: kcal, protein: n["proteins_100g"] ?? 0, carbs: n["carbohydrates_100g"] ?? 0, fat: n["fat_100g"] ?? 0),
                            portions: portions)
        }
        return nil
    }
}
