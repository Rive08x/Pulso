import SwiftUI
import PulsoCore

/// One color per metric, the same on the watch, the complications and the iPhone.
enum Palette {
    static let energy = Color(red: 0.20, green: 0.88, blue: 0.82)
    static let energy2 = Color(red: 0.49, green: 0.95, blue: 0.49)
    static let recovery = Color(red: 0.30, green: 0.85, blue: 0.39)
    static let amber = Color(red: 1.00, green: 0.76, blue: 0.24)
    static let red = Color(red: 1.00, green: 0.27, blue: 0.23)
    static let strain = Color(red: 1.00, green: 0.62, blue: 0.04)
    static let sleep = Color(red: 0.54, green: 0.52, blue: 1.00)
    static let stress = Color(red: 0.77, green: 0.42, blue: 0.96)
    static let food = Color(red: 1.00, green: 0.44, blue: 0.38)
    static let heart = Color(red: 1.00, green: 0.22, blue: 0.37)

    static let energyGradient = AngularGradient(colors: [energy, energy2, energy], center: .center,
                                                startAngle: .degrees(-90), endAngle: .degrees(270))

    static func zone(_ z: Zone?) -> Color {
        switch z {
        case .green: return recovery
        case .amber: return amber
        case .red: return red
        case nil: return .gray
        }
    }
}

/// A progress ring like the Activity rings.
struct Ring<S: ShapeStyle>: View {
    var progress: Double
    var lineWidth: CGFloat
    var style: S
    var track: Color

    init(progress: Double, lineWidth: CGFloat, style: S, track: Color) {
        self.progress = progress
        self.lineWidth = lineWidth
        self.style = style
        self.track = track
    }

    var body: some View {
        ZStack {
            Circle().stroke(track.opacity(0.22), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(style, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.6), value: progress)
        }
        .padding(lineWidth / 2)
    }
}

extension Ring where S == Color {
    init(progress: Double, lineWidth: CGFloat, color: Color) {
        self.init(progress: progress, lineWidth: lineWidth, style: color, track: color)
    }
}

extension Double {
    var kcalText: String { Int(self.rounded()).formatted(.number.locale(Locale(identifier: "es_MX"))) }
}

extension Int {
    var grouped: String { self.formatted(.number.locale(Locale(identifier: "es_MX"))) }
}
