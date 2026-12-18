import SwiftUI
import Charts
import PulsoCore

// MARK: - Small building blocks

struct BigNumber: View {
    let value: Int?
    var suffix: String = ""
    var color: Color = .white

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 3) {
            Text(value.map { "\($0)" } ?? "—")
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .foregroundStyle(color)
                .contentTransition(.numericText())
            if !suffix.isEmpty {
                Text(suffix).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            }
        }
    }
}

struct Chip: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(color.opacity(0.22), in: Capsule())
            .foregroundStyle(color)
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var color: Color = .white
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value).fontWeight(.semibold).foregroundStyle(color)
        }
        .font(.system(size: 14, design: .rounded))
    }
}

struct CalibratingNote: View {
    var body: some View {
        Text("Calibrando: mejora con cada día que uses el reloj.")
            .font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
    }
}

struct MiniStat: View {
    let value: Int?
    let progress: Double
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Ring(progress: progress, lineWidth: 4, color: color).frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(value.map { "\($0)" } ?? "—").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(color)
                Text(label).font(.system(size: 10, design: .rounded)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

struct AreaChart: View {
    let points: [ChartPoint]
    let color: Color
    var yMax: Double = 100

    var body: some View {
        Chart(points) { p in
            AreaMark(x: .value("Hora", p.date), y: .value("Valor", p.value))
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.45), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.catmullRom)
            LineMark(x: .value("Hora", p.date), y: .value("Valor", p.value))
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .interpolationMethod(.catmullRom)
        }
        .chartYScale(domain: 0...yMax)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 4)) { _ in
                AxisValueLabel(format: .dateTime.hour(.defaultDigits(amPM: .omitted)))
            }
        }
    }
}

// MARK: - Pages

struct TodayPage: View {
    @EnvironmentObject var store: AppStore
    var s: DaySnapshot? { store.snapshot }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ZStack {
                        Ring(progress: Double(s?.energy ?? 0) / 100, lineWidth: 9, style: Palette.energyGradient, track: Palette.energy)
                        VStack(spacing: 0) {
                            Text(s?.energy.map { "\($0)" } ?? "—").font(.system(size: 26, weight: .heavy, design: .rounded))
                            Text("ENERGÍA").font(.system(size: 8, weight: .heavy, design: .rounded)).foregroundStyle(Palette.energy)
                        }
                    }
                    .frame(width: 78, height: 78)
                    VStack(alignment: .leading, spacing: 4) {
                        MiniStat(value: s?.recovery, progress: Double(s?.recovery ?? 0) / 100, color: Palette.zone(s?.zone), label: "Recup.")
                        MiniStat(value: s?.strain, progress: Double(s?.strain ?? 0) / 100, color: Palette.strain, label: "Esfuerzo")
                        MiniStat(value: s?.sleepScore, progress: Double(s?.sleepScore ?? 0) / 100, color: Palette.sleep, label: "Sueño")
                    }
                }
                Text(s?.coach ?? "Leyendo tus datos de Salud…")
                    .font(.system(size: 13, design: .rounded))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                let week = store.weekTraining
                HStack(spacing: 6) {
                    Ring(progress: Double(week.done) / Double(max(1, week.planned)), lineWidth: 4, color: Palette.strain).frame(width: 20, height: 20)
                    Text("Entrenos esta semana: \(week.done) de \(week.planned)").font(.system(size: 12, design: .rounded))
                }
                if s?.calibrating == true { CalibratingNote() }
                Text("\(ProvisionInfo.version) · \(ProvisionInfo.summary)").font(.system(size: 9, design: .rounded)).foregroundStyle(.tertiary)
                if !ProvisionInfo.hasHealthKit && !AppStore.demo {
                    Text("Esta instalación no tiene permiso de Salud. Reinstala con el instalador nuevo.")
                        .font(.system(size: 11, design: .rounded)).foregroundStyle(Palette.amber)
                }
            }
        }
        .navigationTitle { Text("Pulso").foregroundStyle(Palette.energy) }
        .containerBackground(Palette.energy.gradient.opacity(0.22), for: .tabView)
    }
}

struct EnergyPage: View {
    @EnvironmentObject var store: AppStore
    var s: DaySnapshot? { store.snapshot }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .lastTextBaseline) {
                    BigNumber(value: s?.energy, suffix: "de 100")
                }
                if let pts = s?.energyPoints, pts.count > 2 {
                    AreaChart(points: pts, color: Palette.energy).frame(height: 62)
                }
                if let s {
                    InfoRow(label: "Sueño", value: String(format: "+%.0f", s.energySleep), color: Palette.recovery)
                    if s.energyRest >= 1 { InfoRow(label: "Descanso", value: String(format: "+%.0f", s.energyRest), color: Palette.recovery) }
                    InfoRow(label: "Actividad", value: String(format: "−%.0f", s.energyActivity), color: Palette.strain)
                    if s.energyStress >= 1 { InfoRow(label: "Estrés", value: String(format: "−%.0f", s.energyStress), color: Palette.stress) }
                }
            }
        }
        .navigationTitle { Text("Energía").foregroundStyle(Palette.energy) }
        .containerBackground(Palette.energy.gradient.opacity(0.18), for: .tabView)
    }
}

struct RecoveryPage: View {
    @EnvironmentObject var store: AppStore
    var s: DaySnapshot? { store.snapshot }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    BigNumber(value: s?.recovery, suffix: "%", color: Palette.zone(s?.zone))
                    Spacer()
                    if let z = s?.zone { Chip(text: z.label, color: Palette.zone(z)) }
                }
                ForEach(s?.recoveryParts ?? []) { p in
                    InfoRow(label: p.name, value: p.value + (p.goodness > 0.5 ? " ↑" : p.goodness < -0.5 ? " ↓" : ""),
                            color: p.goodness < -0.5 ? Palette.amber : .white)
                }
                if s?.recovery == nil {
                    Text("Duerme con el reloj puesto para medir tu recuperación.").font(.system(size: 13, design: .rounded)).foregroundStyle(.secondary)
                }
                if s?.calibrating == true { CalibratingNote() } else {
                    Text("Comparado con tus 60 días").font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle { Text("Recuperación").foregroundStyle(Palette.recovery) }
        .containerBackground(Palette.zone(s?.zone).gradient.opacity(0.2), for: .tabView)
    }
}

struct SleepPage: View {
    @EnvironmentObject var store: AppStore
    var s: DaySnapshot? { store.snapshot }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    BigNumber(value: s?.sleepScore, color: Palette.sleep)
                    if let a = s?.sleepAsleep {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Sleep.format(minutes: a)).font(.system(size: 15, weight: .heavy, design: .rounded))
                            Text("de \(Sleep.format(minutes: s?.sleepNeed ?? 480))").font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                        }
                    }
                }
                if let s, s.sleepDeep + s.sleepREM + s.sleepCore > 0 {
                    StageBar(s: s)
                }
                if let d = s?.sleepDebt { InfoRow(label: "Deuda (7 días)", value: Sleep.format(minutes: d), color: d > 60 ? Palette.amber : .white) }
                if let b = s?.bedtime { InfoRow(label: "Dormir hoy", value: Sleep.clock(minutesAfterMidnight: b)) }
            }
        }
        .navigationTitle { Text("Sueño").foregroundStyle(Palette.sleep) }
        .containerBackground(Palette.sleep.gradient.opacity(0.22), for: .tabView)
    }
}

struct SleepStagePart: Identifiable {
    var id: String { name }
    let name: String
    let minutes: Double
    let color: Color

    static func parts(_ s: DaySnapshot) -> [SleepStagePart] {
        [SleepStagePart(name: "Despierto", minutes: s.sleepAwake, color: Color(red: 1, green: 0.48, blue: 0.42)),
         SleepStagePart(name: "REM", minutes: s.sleepREM, color: Color(red: 0.42, green: 0.77, blue: 1)),
         SleepStagePart(name: "Básico", minutes: s.sleepCore, color: Color(red: 0.24, green: 0.48, blue: 1)),
         SleepStagePart(name: "Profundo", minutes: s.sleepDeep, color: Color(red: 0.48, green: 0.42, blue: 1))]
    }
}

struct StageBar: View {
    let s: DaySnapshot
    var body: some View {
        let parts = SleepStagePart.parts(s)
        let total = max(1, parts.reduce(0) { $0 + $1.minutes })
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { g in
                HStack(spacing: 1) {
                    ForEach(parts) { p in
                        RoundedRectangle(cornerRadius: 2).fill(p.color).frame(width: max(1, g.size.width * p.minutes / total))
                    }
                }
            }
            .frame(height: 8)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 1) {
                ForEach(parts) { p in
                    HStack(spacing: 3) {
                        Circle().fill(p.color).frame(width: 5, height: 5)
                        Text("\(p.name) \(Sleep.format(minutes: p.minutes))").font(.system(size: 10, design: .rounded)).lineLimit(1)
                    }
                }
            }
        }
    }
}

struct StressPage: View {
    @EnvironmentObject var store: AppStore
    var s: DaySnapshot? { store.snapshot }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    BigNumber(value: s?.stress)
                    Spacer()
                    if let v = s?.stress { Chip(text: StressLevel(score: Double(v)).rawValue, color: Palette.stress) }
                }
                if let pts = s?.stressPoints, pts.count > 2 {
                    AreaChart(points: pts, color: Palette.stress).frame(height: 56)
                } else {
                    Text("Se mide cuando estás quieto y despierto.").font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary)
                }
                NavigationLink {
                    StressCheckView()
                } label: {
                    Text("Medir ahora").bold().frame(maxWidth: .infinity)
                }
                .tint(Palette.stress)
            }
        }
        .navigationTitle { Text("Estrés").foregroundStyle(Palette.stress) }
        .containerBackground(Palette.stress.gradient.opacity(0.2), for: .tabView)
    }
}
