import SwiftUI
import WidgetKit
import PulsoCore

struct PulsoEntry: TimelineEntry {
    let date: Date
    let snapshot: DaySnapshot
}

/// No App Group on a free account, so the complication computes its own numbers from HealthKit.
struct PulsoProvider: TimelineProvider {
    func placeholder(in context: Context) -> PulsoEntry { PulsoEntry(date: Date(), snapshot: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (PulsoEntry) -> Void) {
        completion(PulsoEntry(date: Date(), snapshot: .placeholder))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PulsoEntry>) -> Void) {
        Task {
            var profile = Profile.example
            let d = HK.profileDefaults()
            if let a = d.age { profile.age = a }
            if let s = d.sex { profile.sex = s }
            let snap = await Engine.compute(Engine.Context(profile: profile, routineName: nil, trainedToday: false))
            let entry = PulsoEntry(date: Date(), snapshot: snap)
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(30 * 60))))
        }
    }
}

struct PulsoComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PulsoEntry
    var s: DaySnapshot { entry.snapshot }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("PULSO").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(Palette.energy)
                HStack(spacing: 6) {
                    Text("Energía \(s.energy.map { "\($0)" } ?? "—")")
                    Text("Recup. \(s.recovery.map { "\($0)" } ?? "—")").foregroundStyle(Palette.zone(s.zone))
                }
                .font(.system(size: 14, weight: .bold, design: .rounded))
                Text("Faltan \(s.kcalLeft.grouped) kcal · \(s.proteinLeft) g prot.")
                    .font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Text("Energía \(s.energy.map { "\($0)" } ?? "—") · Recup. \(s.recovery.map { "\($0)" } ?? "—")")
        case .accessoryCorner:
            Text("\(s.energy.map { "\($0)" } ?? "—")")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .widgetLabel { Gauge(value: Double(s.energy ?? 0), in: 0...100) { Text("E") }.tint(Palette.energyGradient) }
        default:
            Gauge(value: Double(s.energy ?? 0), in: 0...100) {
                Text("E")
            } currentValueLabel: {
                Text(s.energy.map { "\($0)" } ?? "—").font(.system(.body, design: .rounded).bold())
            }
            .gaugeStyle(.accessoryCircular)
            .tint(Palette.energyGradient)
        }
    }
}

@main
struct PulsoWidgets: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PulsoEnergy", provider: PulsoProvider()) { entry in
            PulsoComplicationView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Pulso")
        .description("Tu energía, recuperación y lo que te falta comer.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}
