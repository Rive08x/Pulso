import SwiftUI
import UIKit
import HealthKit
import PulsoCore

/// Everything of the last 7 days in one place, plus a text to paste to Claude so the plan can be adjusted each week.
struct WeeklyReportView: View {
    @EnvironmentObject var store: AppStore
    @State private var report: String?
    @State private var note = ""
    @State private var copied = false

    var body: some View {
        List {
            Section {
                if let r = report {
                    Text(r).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                } else {
                    ProgressView("Juntando tu semana…")
                }
            } header: {
                Text("Últimos 7 días")
            }
            Section {
                TextField("¿Cómo te sentiste? ¿Algo que cambiar?", text: $note, axis: .vertical)
                Button {
                    UIPasteboard.general.string = fullText
                    copied = true
                } label: {
                    Label(copied ? "Copiado: pégalo en el chat con Claude" : "Copiar para Claude", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .disabled(report == nil)
            } footer: {
                Text("Cada semana, cuando renueves la firma, pégalo en el chat: Claude ajusta tu plan, tus rutinas y agrega los alimentos que no encontró.")
            }
            if !store.state.unknownFoods.isEmpty {
                Section {
                    ForEach(store.state.unknownFoods) { f in
                        VStack(alignment: .leading) {
                            Text(f.text)
                            Text(f.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { store.state.unknownFoods.remove(atOffsets: $0) }
                    if FoodEstimator.aiAvailable {
                        Button("Estimarlos con la IA del iPhone") {
                            Task {
                                for f in store.state.unknownFoods {
                                    if let item = await FoodEstimator.resolve(f.text) {
                                        store.state.customFoods.append(item)
                                        store.state.unknownFoods.removeAll { $0.id == f.id }
                                    }
                                }
                            }
                        }
                    }
                } header: {
                    Text("Alimentos por agregar (\(store.state.unknownFoods.count))")
                } footer: {
                    Text("Lo que le dijiste a Siri y no estaba en el menú. Van incluidos en el texto para Claude.")
                }
            }
        }
        .navigationTitle("Mi semana")
        .task { report = await build() }
    }

    var fullText: String {
        var t = "REPORTE PULSO\n" + (report ?? "")
        if !store.state.unknownFoods.isEmpty {
            t += "\nALIMENTOS QUE NO ENCONTRÉ:\n" + store.state.unknownFoods.map { "- \($0.text)" }.joined(separator: "\n") + "\n"
        }
        if !note.isEmpty { t += "\nCÓMO ME SENTÍ:\n\(note)\n" }
        return t
    }

    func build() async -> String {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let start = cal.date(byAdding: .day, value: -7, to: today)!
        let prevStart = cal.date(byAdding: .day, value: -14, to: today)!
        var out = "Semana del \(start.formatted(date: .abbreviated, time: .omitted)) al \(Date().formatted(date: .abbreviated, time: .omitted))\n\n"

        // Training
        let logs = store.state.logs.filter { $0.start >= start }
        let prev = store.state.logs.filter { $0.start >= prevStart && $0.start < start }
        let planned = store.state.routines.reduce(0) { $0 + $1.weekdays.count }
        out += "ENTRENO: \(logs.count) de \(planned) sesiones"
        out += " (semana anterior: \(prev.count))\n"
        for l in logs {
            out += "- \(l.start.formatted(.dateTime.weekday(.abbreviated).day())) \(l.routineName): \(l.workingSets.count) series, \(Int(l.volume).grouped) kg de volumen, \(l.minutes) min"
            if let e = l.effort { out += ", esfuerzo \(e)/10" }
            out += "\n"
        }
        // Best sets vs before
        var bests: [String] = []
        for id in Set(logs.flatMap { $0.sets.map(\.exerciseId) }) {
            let now = logs.flatMap(\.workingSets).filter { $0.exerciseId == id }
            let before = store.state.logs.filter { $0.start < start }.flatMap(\.workingSets).filter { $0.exerciseId == id }
            guard let top = now.max(by: { Progression.e1RM(weight: $0.weight, reps: $0.reps) < Progression.e1RM(weight: $1.weight, reps: $1.reps) }) else { continue }
            let name = store.exercise(id)?.name ?? id
            let unit = (top.unit ?? .kg) == .seconds ? "s" : (top.unit ?? .kg).unit
            let topText = top.unit == .seconds ? "\(top.reps) s" : "\(Progression.formatKg(top.weight)) \(unit) × \(top.reps)"
            let beforeBest = before.map { Progression.e1RM(weight: $0.weight, reps: $0.reps) }.max() ?? 0
            let pr = Progression.e1RM(weight: top.weight, reps: top.reps) > beforeBest + 0.01 && !before.isEmpty ? " ★ récord" : ""
            bests.append("- \(name): \(topText)\(pr)")
        }
        if !bests.isEmpty { out += "Mejores series:\n" + bests.sorted().joined(separator: "\n") + "\n" }
        let sets = Progression.weeklySets(logs: logs, since: start, lookup: { store.exercise($0) })
        if !sets.isEmpty {
            out += "Series por músculo: " + Muscle.allCases.compactMap { m in sets[m].map { "\(m.label) \(Int($0))" } }.joined(separator: ", ") + "\n"
        }

        // Food
        let kcal = (try? await HK.series(.dietaryEnergyConsumed, from: start, to: today, unit: HK.kcal, sum: true)) ?? []
        let prot = (try? await HK.series(.dietaryProtein, from: start, to: today, unit: HK.gram, sum: true)) ?? []
        let target = store.snapshot?.targets
        out += "\nCOMIDA (meta \(target?.kcal.grouped ?? "?") kcal, \(target?.protein ?? 0) g proteína):\n"
        if kcal.isEmpty { out += "- Sin registros\n" }
        for k in kcal {
            let p = prot.first { cal.isDate($0.start, inSameDayAs: k.start) }?.value ?? 0
            out += "- \(k.start.formatted(.dateTime.weekday(.abbreviated).day())): \(Int(k.value).grouped) kcal, \(Int(p)) g prot.\n"
        }
        if let avg = Stats.mean(kcal.map(\.value)) {
            out += "Promedio: \(Int(avg).grouped) kcal y \(Int(Stats.mean(prot.map(\.value)) ?? 0)) g de proteína. Días registrados: \(kcal.count) de 7\n"
        }

        // Body weight
        let weights = (try? await HK.samples(.bodyMass, from: cal.date(byAdding: .day, value: -28, to: today)!, unit: HK.kg)) ?? []
        out += "\nPESO: "
        if weights.isEmpty { out += "sin pesajes\n" } else {
            out += weights.suffix(6).map { "\($0.start.formatted(.dateTime.day().month(.abbreviated))) \(String(format: "%.1f", $0.value))" }.joined(separator: " · ") + " kg\n"
            if let a = BulkLevel.advice(weights: weights.map { (date: $0.start, kg: $0.value) }, start: store.state.profile.bulkStart) { out += a.text + "\n" }
        }

        // Sleep and recovery
        let nights = HK.nights((try? await HK.sleepSegments(days: 8)) ?? []).filter { $0.day > start }
        if let avg = Stats.mean(nights.map { $0.night.asleep }) {
            out += "\nSUEÑO: promedio \(Sleep.format(minutes: avg)) por noche (\(nights.count) noches)\n"
        }
        if let s = store.snapshot {
            out += "Hoy: recuperación \(s.recovery.map { "\($0) %" } ?? "—"), energía \(s.energy.map { "\($0)" } ?? "—")\n"
        }
        out += "\nPLAN ACTUAL: " + store.state.routines.map { "\($0.name) (\($0.weekdayText))" }.joined(separator: "; ") + "\n"
        return out
    }
}
