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

    public init(sex: Sex, age: Int, heightCm: Double, weightKg: Double, goal: Goal) {
        self.sex = sex
        self.age = age
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.goal = goal
    }

    public static let example = Profile(sex: .male, age: 22, heightCm: 175, weightKg: 75, goal: .gain)
}

public struct MacroTargets: Codable, Sendable, Equatable {
    public var kcal: Int
    public var protein: Int
    public var carbs: Int
    public var fat: Int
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
