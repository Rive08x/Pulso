import Foundation

/// Small robust-statistics toolkit shared by every score.
public enum Stats {
    public static func median(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted()
        let n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }

    /// Median absolute deviation.
    public static func mad(_ xs: [Double]) -> Double? {
        guard let m = median(xs) else { return nil }
        return median(xs.map { abs($0 - m) })
    }

    public static func mean(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }

    public static func sd(_ xs: [Double]) -> Double? {
        guard xs.count > 1, let m = mean(xs) else { return nil }
        let v = xs.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(xs.count - 1)
        return v.squareRoot()
    }

    public static func clamp(_ x: Double, _ lo: Double, _ hi: Double) -> Double {
        min(hi, max(lo, x))
    }

    public static func logistic(_ x: Double) -> Double {
        1 / (1 + exp(-x))
    }

    /// Least-squares slope of y over x.
    public static func slope(_ pts: [(x: Double, y: Double)]) -> Double? {
        guard pts.count >= 2 else { return nil }
        let n = Double(pts.count)
        let mx = pts.reduce(0) { $0 + $1.x } / n
        let my = pts.reduce(0) { $0 + $1.y } / n
        let num = pts.reduce(0) { $0 + ($1.x - mx) * ($1.y - my) }
        let den = pts.reduce(0) { $0 + ($1.x - mx) * ($1.x - mx) }
        return den == 0 ? nil : num / den
    }
}

/// A personal baseline: median and a robust spread (MAD scaled to a standard deviation).
public struct Baseline: Codable, Equatable, Sendable {
    public let median: Double
    public let spread: Double
    public let count: Int

    public init(median: Double, spread: Double, count: Int) {
        self.median = median
        self.spread = spread
        self.count = count
    }

    /// - Parameter minSpread: floor for the spread so a very steady history doesn't explode z-scores.
    public init?(_ values: [Double], minSpread: Double) {
        guard let m = Stats.median(values), let d = Stats.mad(values) else { return nil }
        self.init(median: m, spread: max(d * 1.4826, minSpread), count: values.count)
    }

    public func z(_ value: Double) -> Double {
        Stats.clamp((value - median) / spread, -4, 4)
    }

    /// Fewer than two weeks of data: scores are shown as "calibrando".
    public var isCalibrating: Bool { count < 14 }
}
