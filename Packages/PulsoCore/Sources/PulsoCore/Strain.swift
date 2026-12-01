import Foundation

public enum Sex: String, Codable, Sendable, CaseIterable {
    case male, female
    public var label: String { self == .male ? "Hombre" : "Mujer" }
}

public struct HRSample: Codable, Sendable, Equatable {
    public let date: Date
    public let bpm: Double
    public init(date: Date, bpm: Double) {
        self.date = date
        self.bpm = bpm
    }
}

/// Training load: Banister TRIMP on heart-rate reserve, a 0–100 daily strain and acute:chronic ratio.
public enum Strain {
    public static func maxHR(age: Int, observed: Double?) -> Double {
        max(208 - 0.7 * Double(age), observed ?? 0)
    }

    public static func trimp(samples: [HRSample], restingHR: Double, maxHR: Double, sex: Sex,
                             maxGapMinutes: Double = 10) -> Double {
        let s = samples.sorted { $0.date < $1.date }
        guard s.count > 1, maxHR > restingHR else { return 0 }
        let (a, b) = sex == .male ? (0.64, 1.92) : (0.86, 1.67)
        var total = 0.0
        for i in 1..<s.count {
            let dt = min(s[i].date.timeIntervalSince(s[i - 1].date) / 60, maxGapMinutes)
            guard dt > 0 else { continue }
            let bpm = (s[i].bpm + s[i - 1].bpm) / 2
            let hrr = Stats.clamp((bpm - restingHR) / (maxHR - restingHR), 0, 1)
            total += dt * hrr * a * exp(b * hrr)
        }
        return total
    }

    /// 0–100, logarithmic: easy day ~20, solid gym ~60, very hard ~85+.
    public static func score(trimp: Double) -> Double {
        100 * (1 - exp(-trimp / 120))
    }

    /// Acute (7 d) : chronic (28 d) load. `daily` is oldest → newest, today last.
    public static func acwr(daily: [Double]) -> Double? {
        guard daily.count >= 14 else { return nil }
        let acute = daily.suffix(7).reduce(0, +) / 7
        let chronicDays = daily.suffix(28)
        let chronic = chronicDays.reduce(0, +) / Double(chronicDays.count)
        return chronic > 1 ? acute / chronic : nil
    }

    public static func formLabel(_ ratio: Double) -> String {
        switch ratio {
        case ..<0.8: return "Descansado"
        case ...1.3: return "Óptima"
        case ...1.5: return "Cargado"
        default: return "Riesgo"
        }
    }
}
