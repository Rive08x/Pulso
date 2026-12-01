import Foundation

/// A 15-minute slice of the day built from HealthKit samples.
public struct Bucket: Sendable {
    public var start: Date
    public var avgHR: Double?
    public var steps: Double
    public var trimp: Double
    public var asleep: Bool
    public var inWorkout: Bool

    public init(start: Date, avgHR: Double?, steps: Double, trimp: Double, asleep: Bool, inWorkout: Bool) {
        self.start = start
        self.avgHR = avgHR
        self.steps = steps
        self.trimp = trimp
        self.asleep = asleep
        self.inWorkout = inWorkout
    }

    public static let length: TimeInterval = 15 * 60
}

public enum StressLevel: String, Sendable {
    case rest = "Descanso", low = "Bajo", medium = "Medio", high = "Alto"
    public init(score: Double) {
        switch score {
        case ..<25: self = .rest
        case ..<50: self = .low
        case ..<75: self = .medium
        default: self = .high
        }
    }
}

public enum Stress {
    /// Stress only exists in still, awake buckets: heart rate above what rest predicts, nudged by HRV.
    public static func bucket(_ b: Bucket, restingHR: Double, hrvZ: Double?) -> Double? {
        guard !b.asleep, !b.inWorkout, b.steps < 100, let hr = b.avgHR else { return nil }
        let excess = hr - (restingHR + 8)
        let sHR = 100 * Stats.logistic((excess - 4) / 4)
        guard let z = hrvZ else { return sHR }
        return Stats.clamp(0.75 * sHR + 0.25 * Stats.clamp(50 - 15 * z, 0, 100), 0, 100)
    }

    public struct Spot: Sendable {
        public let score: Int
        public let level: StressLevel
        public let meanHR: Int
        public let baseHR: Int
        public let stability: String
    }

    /// The 60-second "Medir ahora" check.
    public static func spot(bpm: [Double], restingHR: Double) -> Spot? {
        guard bpm.count >= 10, let m = Stats.mean(bpm) else { return nil }
        let sd = Stats.sd(bpm) ?? 0
        let excess = m - (restingHR + 5)
        let score = 100 * Stats.logistic((excess - 4) / 4)
        let stability = sd < 2 ? "Estable" : (sd < 4 ? "Algo variable" : "Variable")
        return Spot(score: Int(score.rounded()), level: StressLevel(score: score),
                    meanHR: Int(m.rounded()), baseHR: Int((restingHR + 5).rounded()), stability: stability)
    }
}

public struct EnergyPoint: Sendable, Identifiable {
    public var id: Date { date }
    public let date: Date
    public let value: Double
}

public struct EnergyResult: Sendable {
    public let points: [EnergyPoint]
    public let current: Int
    public let sleepRecharge: Double
    public let restRecharge: Double
    public let activityDrain: Double
    public let stressDrain: Double
    public let baseDrain: Double
}

/// Body energy, 0–100, simulated bucket by bucket: sleep and calm rest recharge, activity and stress drain.
public enum Energy {
    public static func simulate(buckets: [Bucket], start: Double, restingHR: Double,
                                recovery: Double?, hrvZ: Double?) -> EnergyResult {
        var e = Stats.clamp(start, 5, 100)
        var pts: [EnergyPoint] = []
        var sleepR = 0.0, restR = 0.0, act = 0.0, stressD = 0.0, base = 0.0
        let quality = 0.7 + 0.6 * ((recovery ?? 60) / 100)

        for b in buckets.sorted(by: { $0.start < $1.start }) {
            var delta = 0.0
            if b.asleep {
                // A full night takes ~30 to ~80, slowing down as the tank fills.
                let r = 3.2 * quality * (1 - e / 110)
                delta += r
                sleepR += r
            } else {
                delta -= 0.55
                base += 0.55
                let a = b.trimp * 0.18
                delta -= a
                act += a
                if let s = Stress.bucket(b, restingHR: restingHR, hrvZ: hrvZ) {
                    if s > 50 {
                        let d = (s - 50) * 0.02
                        delta -= d
                        stressD += d
                    } else if s < 25, let hr = b.avgHR, hr < restingHR + 5, b.steps < 30 {
                        let r = 0.35 * quality
                        delta += r
                        restR += r
                    }
                }
            }
            e = Stats.clamp(e + delta, 5, 100)
            pts.append(EnergyPoint(date: b.start.addingTimeInterval(Bucket.length), value: e))
        }
        return EnergyResult(points: pts, current: Int(e.rounded()), sleepRecharge: sleepR, restRecharge: restR,
                            activityDrain: act, stressDrain: stressD, baseDrain: base)
    }
}
