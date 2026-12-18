import Foundation
import PulsoCore

/// Something you said that isn't in the menu yet. Claude adds these every week.
struct PendingFood: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var date = Date()
}

extension AppStore {
    /// Logs whatever you said ("tres huevos con jamón y una coca") and answers like a coach.
    /// Unknown foods: on the iPhone they are estimated (on-device AI, then Open Food Facts); otherwise saved as pending.
    func logSpoken(_ text: String) async -> String {
        var (found, missing) = FoodParser.parseDetailed(text, db: foodDatabase)
        var stillMissing: [String] = []
        for piece in missing {
            #if os(iOS)
            if let item = await FoodEstimator.resolve(piece) {
                if !state.customFoods.contains(where: { $0.id == item.id }) { state.customFoods.append(item) }
                if let p = FoodParser.parseDetailed(piece, db: foodDatabase).found.first {
                    found.append(p)
                    continue
                }
            }
            #endif
            stillMissing.append(piece)
        }
        if !stillMissing.isEmpty {
            state.unknownFoods.append(contentsOf: stillMissing.map { PendingFood(text: $0) })
            #if os(watchOS)
            for t in stillMissing { Sync.shared.send(unknownFood: t) }
            #endif
        }
        guard !found.isEmpty else {
            return "No encontré «\(text)» en el menú. Lo guardé para agregarlo; mientras, búscalo a mano en Pulso."
        }
        let entries = found.map { $0.entry() }
        await log(entries)
        let total = entries.reduce(Nutrients.zero) { $0 + $1.nutrients }
        let what = entries.map { $0.quantity == 1 && $0.portionName != "g" ? $0.name : "\($0.servingText) de \($0.name)" }
            .joined(separator: ", ")
        var msg = "Anoté \(what): \(Int(total.kcal)) kcal y \(Int(total.protein)) g de proteína."
        if let s = snapshot {
            msg += s.kcalLeft > 0 ? " Te faltan \(s.kcalLeft.grouped) kcal y \(s.proteinLeft) g de proteína." : " Ya llegaste a tu meta de hoy."
        }
        if !stillMissing.isEmpty { msg += " No encontré: \(stillMissing.joined(separator: ", ")); lo guardé para agregarlo." }
        return msg
    }

    func receive(unknownFood text: String) {
        guard !state.unknownFoods.contains(where: { $0.text == text }) else { return }
        state.unknownFoods.append(PendingFood(text: text))
    }

    /// "Te faltan 1,970 kcal y 95 g de proteína. Ahora toca: Barrita."
    var statusSentence: String {
        guard let s = snapshot else { return "Abre Pulso un momento para leer tus datos." }
        var msg = s.kcalLeft > 0 ? "Te faltan \(s.kcalLeft.grouped) kcal y \(s.proteinLeft) g de proteína." : "Ya llegaste a tu meta de comida de hoy."
        if let m = mealNow { msg += " Ahora toca: \(m.name)." }
        else if let n = todayPlan.next(after: minutesNow) { msg += " Lo siguiente: \(n.name) a las \(n.clock)." }
        return msg
    }
}
