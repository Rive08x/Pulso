import WidgetKit
import SwiftUI
import HealthKit

/// Phase 0 complication: proves a widget extension can read HealthKit without an App Group.
struct HeartEntry: TimelineEntry {
    let date: Date
    let bpm: Int?
}

struct HeartProvider: TimelineProvider {
    func placeholder(in context: Context) -> HeartEntry {
        HeartEntry(date: Date(), bpm: 62)
    }

    func getSnapshot(in context: Context, completion: @escaping (HeartEntry) -> Void) {
        completion(HeartEntry(date: Date(), bpm: 62))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HeartEntry>) -> Void) {
        Task {
            let reading = try? await HealthProbe.latest(.heartRate, unit: HealthProbe.bpm)
            let entry = HeartEntry(date: Date(), bpm: reading.map { Int($0.value.rounded()) })
            let next = Date().addingTimeInterval(15 * 60)
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }
}

struct HeartComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HeartEntry

    private var value: String { entry.bpm.map(String.init) ?? "--" }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("Pulso", systemImage: "heart.fill")
                    .font(.headline)
                    .foregroundStyle(.red)
                Text("\(value) bpm")
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                Text(entry.date, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        case .accessoryInline:
            Label("\(value) bpm", systemImage: "heart.fill")
        case .accessoryCorner:
            Image(systemName: "heart.fill")
                .foregroundStyle(.red)
                .widgetLabel("\(value) bpm")
        default:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "heart.fill")
                        .font(.caption2)
                        .foregroundStyle(.red)
                    Text(value)
                        .font(.system(.title3, design: .rounded).weight(.semibold))
                }
            }
        }
    }
}

@main
struct PulsoWidgets: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PulsoHeart", provider: HeartProvider()) { entry in
            HeartComplicationView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Pulso · FC")
        .description("Tu última frecuencia cardiaca.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}
