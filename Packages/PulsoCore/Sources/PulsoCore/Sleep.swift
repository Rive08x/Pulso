import Foundation

public enum SleepStage: String, Codable, Sendable {
    case inBed, awake, core, deep, rem, unspecified

    public var isAsleep: Bool { self == .core || self == .deep || self == .rem || self == .unspecified }
}

public struct SleepSegment: Codable, Sendable, Equatable {
    public let start: Date
    public let end: Date
    public let stage: SleepStage
    public init(start: Date, end: Date, stage: SleepStage) {
        self.start = start
        self.end = end
        self.stage = stage
    }
    public var minutes: Double { end.timeIntervalSince(start) / 60 }
}

/// One night summarised from Apple's sleep-analysis samples.
public struct SleepNight: Sendable {
    public let asleep: Double
    public let deep: Double
    public let rem: Double
    public let core: Double
    public let awake: Double
    public let bedtime: Date?
    public let wake: Date?
    public let interruptions: Int

    public init(segments: [SleepSegment]) {
        let s = segments.filter { $0.stage != .inBed }.sorted { $0.start < $1.start }
        func total(_ st: SleepStage) -> Double { s.filter { $0.stage == st }.reduce(0) { $0 + $1.minutes } }
        deep = total(.deep)
        rem = total(.rem)
        core = total(.core) + total(.unspecified)
        awake = total(.awake)
        asleep = deep + rem + core
        let sleeping = s.filter { $0.stage.isAsleep }
        bedtime = sleeping.first?.start
        wake = sleeping.last?.end
        // An awakening counts when 2+ minutes awake sit between sleep.
        var count = 0
        for (i, seg) in s.enumerated() where seg.stage == .awake && seg.minutes >= 2 {
            let before = s[..<i].contains { $0.stage.isAsleep }
            let after = s[(i + 1)...].contains { $0.stage.isAsleep }
            if before && after { count += 1 }
        }
        interruptions = count
    }

    public var efficiency: Double {
        guard let b = bedtime, let w = wake else { return 0 }
        let span = w.timeIntervalSince(b) / 60
        return span > 0 ? Stats.clamp(asleep / span, 0, 1) : 0
    }

    public var hasStages: Bool { deep + rem > 0 }
}

public struct SleepResult: Sendable {
    public let score: Int
    public let needMinutes: Double
    public let asleepMinutes: Double
    public let debtMinutes: Double
    /// Minutes after midnight.
    public let suggestedBedtime: Double?
}

public enum Sleep {
    public static let defaultNeed: Double = 480

    public static func need(base: Double = defaultNeed, debt7: Double, strainYesterday: Double?) -> Double {
        base + min(60, debt7 * 0.25) + (strainYesterday ?? 0) / 100 * 30
    }

    public static func debt(asleepLast7: [Double], need: Double) -> Double {
        asleepLast7.suffix(7).reduce(0) { $0 + max(0, need - $1) }
    }

    /// Minutes after noon, so bedtimes around midnight average correctly.
    static func fromNoon(_ d: Date, _ cal: Calendar) -> Double {
        let c = cal.dateComponents([.hour, .minute], from: d)
        let m = Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
        return (m + 720).truncatingRemainder(dividingBy: 1440)
    }

    public static func score(night n: SleepNight, need: Double, typicalBedtimes: [Date], calendar: Calendar = .current) -> Int {
        let duration = 40 * min(1, n.asleep / max(need, 1))
        let restorative = n.hasStages ? 20 * min(1, (n.deep + n.rem) / max(n.asleep * 0.45, 1)) : 14
        let efficiency = 15 * n.efficiency
        var consistency = 10.0
        if let b = n.bedtime, typicalBedtimes.count >= 3,
           let med = Stats.median(typicalBedtimes.map { fromNoon($0, calendar) }) {
            let dev = abs(fromNoon(b, calendar) - med)
            consistency = 15 * max(0, 1 - dev / 120)
        }
        let calm = 10 * max(0, 1 - Double(n.interruptions) / 8)
        return Int((duration + restorative + efficiency + consistency + calm).rounded())
    }

    public static func suggestedBedtime(typicalWakes: [Date], need: Double, calendar: Calendar = .current) -> Double? {
        let mins = typicalWakes.map { d -> Double in
            let c = calendar.dateComponents([.hour, .minute], from: d)
            return Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
        }
        guard let wake = Stats.median(mins) else { return nil }
        let bed = wake - need - 15
        return (bed + 1440).truncatingRemainder(dividingBy: 1440)
    }

    public static func format(minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return m >= 60 ? "\(m / 60) h \(String(format: "%02d", m % 60)) m" : "\(m) m"
    }

    public static func clock(minutesAfterMidnight m: Double) -> String {
        let v = Int(m.rounded()) % 1440
        return String(format: "%d:%02d", v / 60, v % 60)
    }
}
