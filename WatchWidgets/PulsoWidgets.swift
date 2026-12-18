import SwiftUI
import WidgetKit
import PulsoCore

// MARK: - Energy / recovery

struct PulsoEntry: TimelineEntry {
    let date: Date
    let snapshot: DaySnapshot
}

/// Uses the numbers the app shared in the last 2 hours; otherwise computes them from HealthKit.
struct PulsoProvider: TimelineProvider {
    func placeholder(in context: Context) -> PulsoEntry { PulsoEntry(date: Date(), snapshot: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (PulsoEntry) -> Void) {
        completion(PulsoEntry(date: Date(), snapshot: SharedData.read()?.snapshot ?? .placeholder))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PulsoEntry>) -> Void) {
        Task {
            let shared = SharedData.read()
            let snap: DaySnapshot
            if let s = shared?.snapshot, Date().timeIntervalSince(s.updated) < 2 * 3600 {
                snap = s
            } else {
                var profile = Profile.alvaro
                let d = HK.profileDefaults()
                if let a = d.age { profile.age = a }
                if let s = d.sex { profile.sex = s }
                snap = await Engine.compute(Engine.Context(profile: profile, routineName: nil, trainedToday: false))
            }
            completion(Timeline(entries: [PulsoEntry(date: Date(), snapshot: snap)], policy: .after(Date().addingTimeInterval(30 * 60))))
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

struct PulsoEnergyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PulsoEnergy", provider: PulsoProvider()) { entry in
            PulsoComplicationView(entry: entry)
                .widgetURL(URL(string: "pulso://hoy"))
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Pulso · Energía")
        .description("Tu energía, recuperación y lo que te falta comer.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

// MARK: - What to eat now

struct MealEntry: TimelineEntry {
    let date: Date
    /// Due now (within 45 min) and not eaten.
    let now: MealSlot?
    let next: MealSlot?
    let kcalLeft: Int?
}

/// One entry at every meal time, so the complication changes on its own through the day.
struct MealProvider: TimelineProvider {
    static let sample = PlanDefaults.schoolDay().slots[2]

    func placeholder(in context: Context) -> MealEntry { MealEntry(date: Date(), now: Self.sample, next: nil, kcalLeft: 1970) }

    func getSnapshot(in context: Context, completion: @escaping (MealEntry) -> Void) {
        completion(entries(from: Date()).first ?? placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MealEntry>) -> Void) {
        let list = entries(from: Date())
        let tomorrow = Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400))
        completion(Timeline(entries: list, policy: .after(min(tomorrow, Date().addingTimeInterval(3 * 3600)))))
    }

    func entries(from start: Date) -> [MealEntry] {
        let cal = Calendar.current
        let data = SharedData.read()
        let plan = data?.plan(for: start) ?? (SchoolCalendar().dayType(start) == .school ? PlanDefaults.schoolDay() : PlanDefaults.freeDay())
        let eaten = data?.eatenNames(on: start) ?? []
        let day = cal.startOfDay(for: start)
        let nowMin = cal.component(.hour, from: start) * 60 + cal.component(.minute, from: start)
        // Moments when what to show changes: 45 min before each meal and at each meal.
        var times: Set<Int> = [nowMin]
        for s in plan.slots {
            times.insert(max(0, s.time - 45))
            times.insert(s.time)
        }
        let kcalLeft = data?.snapshot?.kcalLeft
        return times.filter { $0 >= nowMin }.sorted().map { m in
            MealEntry(date: m == nowMin ? start : day.addingTimeInterval(TimeInterval(m * 60)),
                      now: plan.current(minutes: m, eatenNames: eaten), next: plan.next(after: m), kcalLeft: kcalLeft)
        }
    }
}

struct MealComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MealEntry

    var slot: MealSlot? { entry.now ?? entry.next }
    var header: String { entry.now != nil ? "AHORA TOCA" : "SIGUIENTE" }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            if let s = slot {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(header) · \(s.clock)").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(Palette.food)
                    Text(s.name).font(.system(size: 15, weight: .bold, design: .rounded)).lineLimit(1)
                    Text(s.summary).font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary).lineLimit(1)
                    Text("\(Int(s.nutrients.kcal)) kcal · \(Int(s.nutrients.protein)) g prot.")
                        .font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text("COMIDA").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(Palette.food)
                    Text("Listo por hoy").font(.system(size: 15, weight: .bold, design: .rounded))
                    if let k = entry.kcalLeft, k > 0 { Text("Te faltan \(k.grouped) kcal").font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .accessoryInline:
            if let s = slot { Text("\(s.clock) \(s.name)") } else { Text("Comida lista por hoy") }
        case .accessoryCorner:
            Image(systemName: "fork.knife")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Palette.food)
                .widgetLabel { Text(slot.map { "\($0.clock) \($0.name)" } ?? "Listo") }
        default:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: entry.now != nil ? "fork.knife.circle.fill" : "fork.knife")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.food)
                    Text(slot?.clock ?? "✓").font(.system(size: 13, weight: .heavy, design: .rounded)).minimumScaleFactor(0.7)
                }
            }
        }
    }
}

struct PulsoMealWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PulsoMeal", provider: MealProvider()) { entry in
            MealComplicationView(entry: entry)
                .widgetURL(URL(string: "pulso://comida"))
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Pulso · Lo que toca")
        .description("Lo que te toca comer ahora según tu plan.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline, .accessoryCorner])
    }
}

// MARK: - Food ring and week

struct DayEntry: TimelineEntry {
    let date: Date
    let eaten: Double
    let target: Double
    let protein: Double
    let proteinTarget: Double
    let weekDone: Int
    let weekPlanned: Int
    let routine: String?

    var kcalLeft: Int { max(0, Int(target - eaten)) }
    static let sample = DayEntry(date: Date(), eaten: 1930, target: 3900, protein: 105, proteinTarget: 180, weekDone: 2, weekPlanned: 5, routine: "Pierna A")
}

struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { .sample }
    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) { completion(entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let tomorrow = Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400))
        completion(Timeline(entries: [entry()], policy: .after(min(tomorrow, Date().addingTimeInterval(2 * 3600)))))
    }

    func entry() -> DayEntry {
        guard let d = SharedData.read() else { return .sample }
        let today = d.eatenDay == SchoolCalendar.key(Date())
        let s = d.snapshot
        return DayEntry(date: Date(), eaten: today ? (s?.eaten.kcal ?? 0) : 0, target: Double(s?.targets.kcal ?? 3900),
                        protein: today ? (s?.eaten.protein ?? 0) : 0, proteinTarget: Double(s?.targets.protein ?? 180),
                        weekDone: d.weekDone ?? 0, weekPlanned: d.weekPlanned ?? 5, routine: d.todayRoutine)
    }
}

struct FoodRingView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry

    var short: String {
        let k = entry.kcalLeft
        return k >= 1000 ? String(format: "%.1fk", Double(k) / 1000) : "\(k)"
    }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("COMIDA · FALTAN \(entry.kcalLeft.grouped) kcal").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(Palette.food)
                ProgressView(value: min(entry.eaten, entry.target), total: max(entry.target, 1)).tint(Palette.food)
                ProgressView(value: min(entry.protein, entry.proteinTarget), total: max(entry.proteinTarget, 1)).tint(Palette.energy)
                Text("Proteína \(Int(entry.protein)) de \(Int(entry.proteinTarget)) g").font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Text("Faltan \(entry.kcalLeft.grouped) kcal")
        case .accessoryCorner:
            Text(short).font(.system(size: 18, weight: .heavy, design: .rounded))
                .widgetLabel { Gauge(value: min(entry.eaten, entry.target), in: 0...max(entry.target, 1)) { Text("kcal") }.tint(Palette.food) }
        default:
            Gauge(value: min(entry.eaten, entry.target), in: 0...max(entry.target, 1)) {
                Image(systemName: "fork.knife")
            } currentValueLabel: {
                Text(short).font(.system(.body, design: .rounded).bold())
            }
            .gaugeStyle(.accessoryCircular)
            .tint(Palette.food)
        }
    }
}

struct WeekView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(entry.routine.map { "Hoy: \($0)" } ?? "Entrenos \(entry.weekDone)/\(entry.weekPlanned)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("GYM · SEMANA").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(Palette.strain)
                Text("\(entry.weekDone) de \(entry.weekPlanned) entrenos").font(.system(size: 15, weight: .bold, design: .rounded))
                Text(entry.routine.map { "Hoy toca \($0)" } ?? "Hoy descansas").font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            Gauge(value: Double(min(entry.weekDone, entry.weekPlanned)), in: 0...Double(max(entry.weekPlanned, 1))) {
                Image(systemName: "dumbbell.fill")
            } currentValueLabel: {
                Text("\(entry.weekDone)/\(entry.weekPlanned)").font(.system(.body, design: .rounded).bold())
            }
            .gaugeStyle(.accessoryCircular)
            .tint(Palette.strain)
        }
    }
}

struct PulsoFoodRingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PulsoFoodRing", provider: DayProvider()) { entry in
            FoodRingView(entry: entry)
                .widgetURL(URL(string: "pulso://comida"))
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Pulso · Comida que falta")
        .description("El anillo de las calorías y la proteína que te faltan hoy.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct PulsoWeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PulsoWeek", provider: DayProvider()) { entry in
            WeekView(entry: entry)
                .widgetURL(URL(string: "pulso://gym"))
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Pulso · Entrenos de la semana")
        .description("Cuántos entrenos llevas esta semana y qué toca hoy.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct PulsoWidgetBundle: WidgetBundle {
    var body: some Widget {
        PulsoMealWidget()
        PulsoFoodRingWidget()
        PulsoWeekWidget()
        PulsoEnergyWidget()
    }
}
