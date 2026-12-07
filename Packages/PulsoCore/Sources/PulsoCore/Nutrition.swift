import Foundation

public enum Goal: String, Codable, CaseIterable, Sendable {
    case gain, maintain, cut

    public var label: String {
        switch self {
        case .gain: return "Ganar músculo"
        case .maintain: return "Mantener"
        case .cut: return "Bajar grasa"
        }
    }

    var surplus: Double {
        switch self {
        case .gain: return 0.08
        case .maintain: return 0
        case .cut: return -0.18
        }
    }
}

public struct Profile: Codable, Sendable, Equatable {
    public var sex: Sex
    public var age: Int
    public var heightCm: Double
    public var weightKg: Double
    public var goal: Goal
    /// Fixed targets from a coach/plan. When set they replace the calculated ones.
    public var customTargets: MacroTargets?
    /// When the current bulk started (drives the "sube de nivel" rule).
    public var bulkStart: Date?
    public var lactoseFree: Bool?
    public var waterGoalMl: Double?
    public var creatineDaily: Bool?
    /// Foods never to suggest ("atún"). nil = the default list.
    public var dislikes: [String]?

    public static let defaultDislikes = ["atún", "salmón", "tilapia", "camarón", "ceviche", "sushi"]
    public var dislikeList: [String] { dislikes ?? Profile.defaultDislikes }

    public init(sex: Sex, age: Int, heightCm: Double, weightKg: Double, goal: Goal, customTargets: MacroTargets? = nil,
                bulkStart: Date? = nil, lactoseFree: Bool? = nil, waterGoalMl: Double? = nil, creatineDaily: Bool? = nil) {
        self.sex = sex
        self.age = age
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.goal = goal
        self.customTargets = customTargets
        self.bulkStart = bulkStart
        self.lactoseFree = lactoseFree
        self.waterGoalMl = waterGoalMl
        self.creatineDaily = creatineDaily
    }

    public static let example = Profile(sex: .male, age: 22, heightCm: 175, weightKg: 75, goal: .gain)

    /// Álvaro's bulk (plan v2, 27 nov 2026): level 2, ~3,900 kcal, lactose-free, creatine 5 g, 3–3.5 L water.
    public static let alvaro = Profile(sex: .male, age: 18, heightCm: 175, weightKg: 59, goal: .gain,
                                       customTargets: MacroTargets(kcal: 3900, protein: 180, carbs: 475, fat: 120),
                                       bulkStart: DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 11, day: 27).date,
                                       lactoseFree: true, waterGoalMl: 3250, creatineDaily: true)
}

/// The three calorie levels of the bulk plan.
public enum BulkLevel {
    public static let levels: [MacroTargets] = [
        MacroTargets(kcal: 3500, protein: 170, carbs: 420, fat: 110),
        MacroTargets(kcal: 3900, protein: 180, carbs: 475, fat: 120),
        MacroTargets(kcal: 4250, protein: 190, carbs: 520, fat: 130),
    ]

    /// Plan rule: first 2 months go up a level if you gain < 0.5 kg/week for 2 weeks (later < 0.25).
    /// After the first month, go down if you gain > 1.1 kg/week.
    public static func advice(weights: [(date: Date, kg: Double)], start: Date?, now: Date = Date()) -> (step: Int, text: String)? {
        let recent = weights.filter { now.timeIntervalSince($0.date) <= 14 * 86_400 }
        guard recent.count >= 3, let first = recent.map(\.date).min(), now.timeIntervalSince(first) >= 6 * 86_400,
              let perDay = Stats.slope(recent.map { (x: $0.date.timeIntervalSince(now) / 86_400, y: $0.kg) }) else { return nil }
        let perWeek = perDay * 7
        let weeks = start.map { now.timeIntervalSince($0) / (7 * 86_400) } ?? 10
        let txt = String(format: "%+.2f kg/sem", perWeek)
        if weeks >= 4 && perWeek > 1.1 { return (-1, "Vas a \(txt): baja un nivel de comida.") }
        let threshold = weeks < 8 ? 0.5 : 0.25
        if weeks >= 2 && perWeek < threshold { return (1, "Vas a \(txt): sube un nivel de comida.") }
        return (0, "Vas a \(txt): vas bien, no cambies nada.")
    }
}

public struct MacroTargets: Codable, Sendable, Equatable {
    public var kcal: Int
    public var protein: Int
    public var carbs: Int
    public var fat: Int

    public init(kcal: Int, protein: Int, carbs: Int, fat: Int) {
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }
}

public enum Nutrition {
    /// Mifflin–St Jeor resting energy.
    public static func bmr(_ p: Profile) -> Double {
        10 * p.weightKg + 6.25 * p.heightCm - 5 * Double(p.age) + (p.sex == .male ? 5 : -161)
    }

    /// Average daily expenditure. Apple's active calories run high, so they count at 85 %.
    public static func tdee(avgBasal: Double?, avgActive: Double?, profile: Profile) -> Double {
        if let b = avgBasal, b > 800 { return b + (avgActive ?? 0) * 0.85 }
        return bmr(profile) * 1.45
    }

    public static func targets(tdee: Double, profile p: Profile, adjustment: Double = 0, trainingDay: Bool) -> MacroTargets {
        let kcal = tdee * (1 + p.goal.surplus) + adjustment + (trainingDay ? 150 : 0)
        let protein = (p.goal == .cut ? 2.2 : 2.0) * p.weightKg
        let fat = 0.9 * p.weightKg
        let carbs = max(0, (kcal - protein * 4 - fat * 9) / 4)
        return MacroTargets(kcal: Int((kcal / 10).rounded()) * 10, protein: Int(protein.rounded()),
                            carbs: Int(carbs.rounded()), fat: Int(fat.rounded()))
    }

    /// Weekly change in kcal from the weight trend (last 21 days), MacroFactor-style.
    public static func weeklyAdjustment(weights: [(date: Date, kg: Double)], goal: Goal, now: Date = Date()) -> Double {
        let recent = weights.filter { now.timeIntervalSince($0.date) <= 21 * 86_400 }
        guard recent.count >= 4, let mean = Stats.mean(recent.map(\.kg)),
              let perDay = Stats.slope(recent.map { (x: $0.date.timeIntervalSince(now) / 86_400, y: $0.kg) })
        else { return 0 }
        let pctWeek = perDay * 7 / mean * 100
        switch goal {
        case .gain: return pctWeek < 0.25 ? 100 : (pctWeek > 0.5 ? -100 : 0)
        case .maintain: return pctWeek < -0.25 ? 100 : (pctWeek > 0.25 ? -100 : 0)
        case .cut: return pctWeek > -0.5 ? -100 : (pctWeek < -1.0 ? 100 : 0)
        }
    }
}
