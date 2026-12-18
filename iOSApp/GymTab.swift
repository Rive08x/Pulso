import SwiftUI
import Charts
import PulsoCore

struct GymTab: View {
    @EnvironmentObject var store: AppStore
    @State private var pasting = false
    @State private var importing = false
    @State private var importStatus: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach($store.state.routines) { $r in
                        NavigationLink {
                            RoutineEditor(routine: $r)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(r.name).bold()
                                    Text(r.weekdays.isEmpty ? "\(r.exercises.count) ejercicios · \(r.totalSets) series" : "\(r.weekdayText) · \(r.totalSets) series")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if store.todayRoutine?.id == r.id { Text("Toca hoy").font(.caption.bold()).foregroundStyle(Palette.strain) }
                            }
                        }
                    }
                    .onDelete { store.state.routines.remove(atOffsets: $0) }
                    .onMove { store.state.routines.move(fromOffsets: $0, toOffset: $1) }
                } header: {
                    Text(store.state.routines.contains { !$0.weekdays.isEmpty } ? "Rutinas por día" : "Rutinas (rotan en orden)")
                }

                Section("Agregar") {
                    Button("Nueva rutina vacía") { store.state.routines.append(Routine(name: "Rutina \(store.state.routines.count + 1)", exercises: [])) }
                    Button("Pegar rutina en texto") { pasting = true }
                    Menu("Plantillas") {
                        Button("Mi plan: Marcy en casa (5 días)") { store.state.routines = RoutinePresets.alvaro; store.state.nextRoutine = 0 }
                        Button("Torso / Pierna (4 días)") { store.state.routines = RoutinePresets.upperLower; store.state.nextRoutine = 0 }
                        Button("Empuje / Jalón / Pierna (3–6 días)") { store.state.routines = RoutinePresets.pushPullLegs; store.state.nextRoutine = 0 }
                    }
                    if !store.state.hevyKey.isEmpty {
                        Button(importing ? "Importando…" : "Importar rutinas de Hevy") {
                            importing = true
                            Task {
                                do {
                                    let client = HevyClient(apiKey: store.state.hevyKey)
                                    async let r = client.routines()
                                    async let t = client.exerciseTemplates()
                                    let routines = HevyClient.convert(try await r, templates: try await t)
                                    store.state.routines.removeAll { $0.hevyId != nil }
                                    store.state.routines += routines
                                    importStatus = "Importé \(routines.count) rutina(s)."
                                } catch {
                                    importStatus = error.localizedDescription
                                }
                                importing = false
                            }
                        }
                        .disabled(importing)
                    }
                    if let s = importStatus { Text(s).font(.footnote) }
                }

                Section {
                    NavigationLink { WeeklyReportView() } label: {
                        Label("Mi semana: reporte para Claude", systemImage: "chart.line.uptrend.xyaxis")
                    }
                }
                WeeklyVolumeSection()

                Section("Historial") {
                    ForEach(store.state.logs.reversed().prefix(30)) { log in
                        NavigationLink {
                            WorkoutDetail(log: log)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(log.routineName).bold()
                                Text("\(log.start.formatted(date: .abbreviated, time: .shortened)) · \(Int(log.volume).grouped) kg · \(log.workingSets.count) series")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if store.state.logs.isEmpty { Text("Tus entrenamientos del reloj aparecen aquí.").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Gym")
            .toolbar { EditButton() }
            .sheet(isPresented: $pasting) { PasteRoutineSheet() }
        }
    }
}

struct WeeklyVolumeSection: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        let since = Calendar.current.date(byAdding: .day, value: -7, to: Date())!
        let sets = Progression.weeklySets(logs: store.state.logs, since: since, lookup: { store.exercise($0) })
        Section {
            if sets.isEmpty {
                Text("Entrena con el reloj para ver tus series por músculo.").foregroundStyle(.secondary)
            } else {
                ForEach(Muscle.allCases.filter { (sets[$0] ?? 0) > 0 }, id: \.self) { m in
                    let v = sets[m] ?? 0
                    HStack {
                        Text(m.label)
                        Spacer()
                        Text(String(format: "%.0f series", v))
                            .foregroundStyle(v < 10 ? Palette.amber : (v > 20 ? Palette.red : Palette.recovery))
                    }
                }
            }
        } header: {
            Text("Series por músculo (7 días)")
        } footer: {
            Text("Para ganar músculo: 10 a 20 series por músculo a la semana.")
        }
    }
}

struct RoutineEditor: View {
    @EnvironmentObject var store: AppStore
    @Binding var routine: Routine
    @State private var adding = false

    var body: some View {
        List {
            TextField("Nombre", text: $routine.name).font(.headline)
            Section("Días") {
                HStack {
                    ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { d in
                        let on = routine.weekdays.contains(d)
                        Button(Routine.weekdayNames[d]) {
                            if on { routine.weekdays.removeAll { $0 == d } } else { routine.weekdays.append(d) }
                        }
                        .buttonStyle(.bordered)
                        .tint(on ? Palette.strain : .gray)
                        .font(.caption2)
                    }
                }
            }
            ForEach($routine.exercises) { $re in
                VStack(alignment: .leading, spacing: 6) {
                    Text(routine.exercise(re.exerciseId)?.name ?? re.exerciseId).bold()
                    if let cue = routine.exercise(re.exerciseId)?.cue { Text(cue).font(.caption).foregroundStyle(.secondary) }
                    Stepper("Series: \(re.sets)", value: $re.sets, in: 1...10)
                    Stepper("Reps: \(re.repMin)–\(re.repMax)", onIncrement: {
                        re.repMax += 1
                    }, onDecrement: {
                        re.repMax = max(re.repMin, re.repMax - 1)
                    })
                    Stepper("Mínimo: \(re.repMin)", value: $re.repMin, in: 1...re.repMax)
                    HStack {
                        Text("Peso inicial (\(routine.exercise(re.exerciseId)?.load.unit ?? "kg"))")
                        Spacer()
                        TextField("kg", value: $re.startWeight, format: .number).keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing).frame(width: 80)
                    }
                }
            }
            .onDelete { routine.exercises.remove(atOffsets: $0) }
            .onMove { routine.exercises.move(fromOffsets: $0, toOffset: $1) }
            Button("Agregar ejercicio") { adding = true }
        }
        .navigationTitle(routine.name)
        .toolbar { EditButton() }
        .sheet(isPresented: $adding) {
            ExercisePicker { e in
                routine.exercises.append(RoutineExercise(exerciseId: e.id, sets: 3, repMin: e.compound ? 6 : 10, repMax: e.compound ? 10 : 15))
            }
        }
    }
}

struct ExercisePicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    let onPick: (Exercise) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(Muscle.allCases, id: \.self) { m in
                    let items = ExerciseLibrary.search(query).filter { $0.primary == m }
                    if !items.isEmpty {
                        Section(m.label) {
                            ForEach(items) { e in
                                Button(e.name) { onPick(e); dismiss() }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Buscar ejercicio")
            .navigationTitle("Ejercicios")
        }
    }
}

struct PasteRoutineSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nombre (ej. Pierna de mi coach)", text: $name)
                Section {
                    TextEditor(text: $text).frame(minHeight: 180)
                } header: {
                    Text("Un ejercicio por línea")
                } footer: {
                    Text("Ejemplo:\nSentadilla 4x6-8 80kg\nPrensa 3x10-12\nCurl femoral 3x12")
                }
                let preview = RoutineTextParser.parse(text, name: name.isEmpty ? "Mi rutina" : name)
                if !preview.exercises.isEmpty {
                    Section("Entendí") {
                        ForEach(preview.exercises) { re in
                            LabeledContent(preview.exercise(re.exerciseId)?.name ?? re.exerciseId, value: re.repText)
                        }
                    }
                }
            }
            .navigationTitle("Pegar rutina")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        store.state.routines.append(RoutineTextParser.parse(text, name: name.isEmpty ? "Mi rutina" : name))
                        dismiss()
                    }
                    .disabled(RoutineTextParser.parse(text).exercises.isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
        }
    }
}

struct WorkoutDetail: View {
    @EnvironmentObject var store: AppStore
    let log: WorkoutLog

    var body: some View {
        List {
            Section {
                LabeledContent("Duración", value: "\(log.minutes) min")
                LabeledContent("Volumen", value: "\(Int(log.volume).grouped) kg")
                if let k = log.kcal { LabeledContent("Calorías", value: "\(Int(k)) kcal") }
                if let h = log.avgHR { LabeledContent("FC promedio", value: "\(Int(h)) lpm") }
                if let e = log.effort { LabeledContent("Esfuerzo", value: "\(e)/10") }
                LabeledContent("Hevy", value: log.sentToHevy ? "Enviado" : "No enviado")
            }
            ForEach(orderedExercises, id: \.self) { id in
                Section(log.exerciseNames[id] ?? store.exercise(id)?.name ?? id) {
                    ForEach(Array(log.sets.filter { $0.exerciseId == id }.enumerated()), id: \.offset) { i, s in
                        HStack {
                            Text("Serie \(i + 1)")
                            Spacer()
                            if s.unit == .seconds {
                                Text("\(s.reps) s").monospacedDigit()
                            } else {
                                Text("\(Progression.formatKg(s.weight)) \((s.unit ?? .kg).unit) × \(s.reps)").monospacedDigit()
                                Text("1RM ≈ \(Int(Progression.e1RM(weight: s.weight, reps: s.reps)))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(log.routineName)
    }

    var orderedExercises: [String] {
        var out: [String] = []
        for s in log.sets where !out.contains(s.exerciseId) { out.append(s.exerciseId) }
        return out
    }
}
