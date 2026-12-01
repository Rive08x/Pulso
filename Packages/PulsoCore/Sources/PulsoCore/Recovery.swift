import Foundation

public enum Zone: String, Codable, Sendable {
    case green, amber, red

    public init(score: Double) {
        self = score >= 67 ? .green : (score >= 34 ? .amber : .red)
    }

    public var label: String {
        switch self {
        case .green: return "Lista"
        case .amber: return "Media"
        case .red: return "Baja"
        }
    }
}

public struct RecoveryInputs: Sendable {
    public var hrvMs: Double?
    public var restingHR: Double?
    public var sleepScore: Double?
    public var respiratoryRate: Double?
    /// Apple's nightly wrist-temperature deviation from its own baseline, in °C.
    public var wristTempDelta: Double?

    public init(hrvMs: Double? = nil, restingHR: Double? = nil, sleepScore: Double? = nil,
                respiratoryRate: Double? = nil, wristTempDelta: Double? = nil) {
        self.hrvMs = hrvMs
        self.restingHR = restingHR
        self.sleepScore = sleepScore
        self.respiratoryRate = respiratoryRate
        self.wristTempDelta = wristTempDelta
    }
}

public struct RecoveryBaselines: Codable, Sendable {
    /// Baseline of ln(HRV SDNN), HRV is log-normal.
    public var lnHRV: Baseline?
    public var restingHR: Baseline?
    public var respiratoryRate: Baseline?

    public init(lnHRV: Baseline? = nil, restingHR: Baseline? = nil, respiratoryRate: Baseline? = nil) {
        self.lnHRV = lnHRV
        self.restingHR = restingHR
        self.respiratoryRate = respiratoryRate
    }

    /// Builds baselines from up to 60 days of daily values.
    public init(hrvDaily: [Double], rhrDaily: [Double], respDaily: [Double]) {
        lnHRV = Baseline(hrvDaily.filter { $0 > 0 }.map { Foundation.log($0) }, minSpread: 0.08)
        restingHR = Baseline(rhrDaily, minSpread: 1.5)
        respiratoryRate = Baseline(respDaily, minSpread: 0.4)
    }

    public var isCalibrating: Bool { lnHRV?.isCalibrating ?? true }
}

public struct RecoveryPart: Sendable, Identifiable {
    public var id: String { name }
    public let name: String
    public let value: String
    /// Positive means better than usual.
    public let goodness: Double
}

public struct RecoveryResult: Sendable {
    public let score: Int
    public let zone: Zone
    public let parts: [RecoveryPart]
    public let calibrating: Bool
}

public enum Recovery {
    public static func compute(_ i: RecoveryInputs, baselines b: RecoveryBaselines) -> RecoveryResult? {
        var terms: [(w: Double, z: Double)] = []
        var parts: [RecoveryPart] = []

        if let h = i.hrvMs, h > 0, let bl = b.lnHRV {
            let z = bl.z(log(h))
            terms.append((0.45, z))
            parts.append(RecoveryPart(name: "VFC (HRV)", value: "\(Int(h.rounded())) ms", goodness: z))
        }
        if let r = i.restingHR, let bl = b.restingHR {
            let z = -bl.z(r)
            terms.append((0.25, z))
            parts.append(RecoveryPart(name: "FC reposo", value: "\(Int(r.rounded())) lpm", goodness: z))
        }
        if let s = i.sleepScore {
            terms.append((0.20, Stats.clamp((s - 75) / 12, -3, 2)))
        }
        if let r = i.respiratoryRate, let bl = b.respiratoryRate {
            let z = -max(0, bl.z(r) - 0.5)
            terms.append((0.05, z))
            parts.append(RecoveryPart(name: "Respiración", value: String(format: "%.1f rpm", r), goodness: z))
        }
        if let t = i.wristTempDelta {
            let z = -max(0, abs(t) - 0.2) / 0.3
            terms.append((0.05, z))
            parts.append(RecoveryPart(name: "Temp. muñeca", value: String(format: "%+.1f °C", t), goodness: z))
        }
        guard !terms.isEmpty else { return nil }

        let wsum = terms.reduce(0) { $0 + $1.w }
        let z = terms.reduce(0) { $0 + $1.w * $1.z } / wsum
        // A normal day (z = 0) lands near 60; one SD better is ~85.
        let score = 100 * Stats.logistic(0.4 + 1.3 * z)
        return RecoveryResult(score: Int(score.rounded()), zone: Zone(score: score),
                              parts: parts, calibrating: b.isCalibrating)
    }
}
