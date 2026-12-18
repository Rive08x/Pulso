import SwiftUI
import PulsoCore

struct GymPage: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var workout: WorkoutManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                if let r = store.todayRoutine {
                    Text(r.name).font(.system(size: 17, weight: .heavy, design: .rounded))
                    Text(r.note ?? "\(r.exercises.count) ejercicios · \(r.totalSets) series · ~\(r.estimatedMinutes) min")
                        .font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                    ForEach(r.exercises.prefix(6)) { re in
                        let e = r.exercise(re.exerciseId)
                        let sug = Progression.suggest(for: re, exercise: e, history: store.allSets, zone: store.snapshot?.zone)
                        HStack {
                            Text(e?.name ?? re.exerciseId).lineLimit(1).minimumScaleFactor(0.75)
                            Spacer(minLength: 4)
                            Text(sug.weight > 0 ? (e?.format(weight: sug.weight) ?? Progression.formatKg(sug.weight)) : re.repText)
                                .fontWeight(.semibold)
                                .foregroundStyle(sug.note?.hasPrefix("Sube") == true ? Palette.strain : .white)
                        }
                        .font(.system(size: 13, design: .rounded))
                    }
                    Button {
                        Task { await workout.begin(r) }
                    } label: {
                        Text(store.trainedToday ? "Entrenar otra vez" : "Empezar").bold().frame(maxWidth: .infinity)
                    }
                    .tint(Palette.strain)
                    Button {
                        Task { await workout.begin(r.short) }
                    } label: {
                        Text("Sin pila: versión de 20 min").frame(maxWidth: .infinity)
                    }
                    .font(.system(size: 13, design: .rounded))
                    NavigationLink("Otra rutina") { RoutinePicker() }
                        .font(.system(size: 13, design: .rounded))
                    MuscleFreshness()
                } else if store.restDay {
                    Text("Hoy descansas").font(.system(size: 17, weight: .heavy, design: .rounded))
                    Text("El músculo crece mientras descansas. Come todo tu plan.")
                        .font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary)
                    NavigationLink("Entrenar de todos modos") { RoutinePicker() }
                        .font(.system(size: 13, design: .rounded))
                    MuscleFreshness()
                } else {
                    Text("Crea tus rutinas en el iPhone.").foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle { Text("Gym").foregroundStyle(Palette.strain) }
        .containerBackground(Palette.strain.gradient.opacity(0.2), for: .tabView)
    }
}

struct RoutinePicker: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var workout: WorkoutManager

    var body: some View {
        List(store.state.routines) { r in
            Button {
                Task { await workout.begin(r) }
            } label: {
                VStack(alignment: .leading) {
                    Text(r.name).bold()
                    Text(r.weekdays.isEmpty ? "\(r.exercises.count) ejercicios" : r.weekdayText).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Rutinas")
    }
}

struct MuscleValue: Identifiable {
    var id: String { muscle.rawValue }
    let muscle: Muscle
    let value: Double
}

struct MuscleFreshness: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        let f = MuscleRecovery.freshness(logs: store.state.logs, recoveryScore: store.snapshot?.recovery.map { Double($0) },
                                         lookup: { store.exercise($0) })
        let tired = f.filter { $0.value < 60 }.sorted { $0.value < $1.value }.map { MuscleValue(muscle: $0.key, value: $0.value) }
        if !tired.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text("Músculos en recuperación").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                ForEach(tired.prefix(4)) { m in
                    HStack {
                        Text(m.muscle.label)
                        Spacer()
                        Text("\(Int(m.value)) %").foregroundStyle(m.value < 30 ? Palette.red : Palette.amber)
                    }
                    .font(.system(size: 12, design: .rounded))
                }
            }
            .padding(.top, 4)
        }
    }
}

// MARK: - Live workout

struct WorkoutFlowView: View {
    @EnvironmentObject var workout: WorkoutManager

    var body: some View {
        NavigationStack {
            if let log = workout.finished {
                WorkoutSummaryView(log: log)
            } else if workout.resting {
                RestView()
            } else {
                SetLoggerView()
            }
        }
    }
}

struct SetLoggerView: View {
    @EnvironmentObject var workout: WorkoutManager
    @FocusState private var focus: Field?
    @State private var confirmEnd = false
    enum Field { case weight, reps }

    var body: some View {
        let inc = max(workout.exercise?.increment ?? 2.5, 0.5)
        let warm = workout.setNumber == 1 ? Progression.warmups(for: workout.weight, exercise: workout.exercise) : []
        ScrollView {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(workout.exercise?.name ?? "Ejercicio")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.strain).lineLimit(2).minimumScaleFactor(0.85)
                    Spacer(minLength: 2)
                    Text(workout.heartRate > 0 ? "♥ \(Int(workout.heartRate))" : "♥ —")
                        .font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Palette.heart)
                }
                HStack {
                    Text("Serie \(workout.setNumber) de \(workout.plannedSets)")
                    Spacer()
                    if let t = workout.lastTimeText { Text(t) }
                }
                .font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    if workout.exercise?.usesWeight != false {
                        valueBox(Progression.formatKg(workout.weight), workout.exercise?.load.unit ?? "kg", .weight,
                                 value: $workout.weight, range: 0...500, step: inc)
                    }
                    valueBox("\(Int(workout.reps))", workout.exercise?.repsUnit ?? "reps", .reps, value: $workout.reps,
                             range: 1...(workout.exercise?.load == .seconds ? 300 : 50), step: workout.exercise?.load == .seconds ? 5 : 1)
                }

                Button {
                    workout.completeSet()
                } label: {
                    Text("Serie hecha ✓").bold().frame(maxWidth: .infinity)
                }
                .tint(Palette.recovery)
                .handGestureShortcut(.primaryAction)

                if let note = workout.suggestion?.note {
                    Text(note).font(.system(size: 11, design: .rounded)).foregroundStyle(Palette.strain)
                }
                if let cue = workout.exercise?.cue {
                    Text(cue).font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                }
                if !warm.isEmpty {
                    Text("Calienta: " + warm.map { "\(Progression.formatKg($0.weight))×\($0.reps)" }.joined(separator: " · "))
                        .font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                }
                if workout.exercise?.barbell == true, workout.weight > 20 {
                    Text("Discos por lado: " + Progression.plates(for: workout.weight).map { Progression.formatKg($0) }.joined(separator: " + "))
                        .font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                }

                HStack {
                    Button("+1 serie") { workout.addSet() }
                    Button("Siguiente") { workout.nextExercise() }
                }
                .font(.system(size: 12, design: .rounded))
                if let e = workout.exercise {
                    NavigationLink("Cambiar ejercicio") { SwapView(current: e) }
                        .font(.system(size: 12, design: .rounded))
                }
                Button("Terminar", role: .destructive) { confirmEnd = true }
                    .font(.system(size: 12, design: .rounded))
            }
        }
        .onAppear { focus = workout.exercise?.usesWeight == false ? .reps : .weight }
        .confirmationDialog("¿Terminar el entrenamiento?", isPresented: $confirmEnd) {
            Button("Terminar y guardar") { Task { await workout.end() } }
            Button("Descartar", role: .destructive) { Task { await workout.cancel() } }
        }
    }

    func valueBox(_ text: String, _ unit: String, _ field: Field, value: Binding<Double>,
                  range: ClosedRange<Double>, step: Double) -> some View {
        VStack(spacing: 0) {
            Text(text).font(.system(size: 26, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1)
            Text(unit).font(.system(size: 10, design: .rounded)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 12).fill(focus == field ? Palette.strain.opacity(0.18) : .white.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(focus == field ? Palette.strain : .clear, lineWidth: 2))
        .focusable()
        .focused($focus, equals: field)
        .digitalCrownRotation(value, from: range.lowerBound, through: range.upperBound, by: step,
                              sensitivity: field == .weight ? .medium : .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .onTapGesture { focus = field }
    }
}

struct SwapView: View {
    @EnvironmentObject var workout: WorkoutManager
    @Environment(\.dismiss) private var dismiss
    let current: Exercise

    var body: some View {
        List(ExerciseLibrary.alternatives(to: current)) { e in
            Button(e.name) {
                workout.swap(to: e)
                dismiss()
            }
        }
        .navigationTitle("Cambiar")
    }
}

struct RestView: View {
    @EnvironmentObject var workout: WorkoutManager

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = max(0, (workout.restEnd ?? ctx.date).timeIntervalSince(ctx.date))
            VStack(spacing: 5) {
                ZStack {
                    Ring(progress: workout.restTotal > 0 ? left / workout.restTotal : 0, lineWidth: 8, color: Palette.strain)
                    VStack(spacing: 0) {
                        Text(String(format: "%d:%02d", Int(left) / 60, Int(left) % 60))
                            .font(.system(size: 28, weight: .heavy, design: .rounded)).monospacedDigit()
                        // Your pulse coming down is the best sign you are ready for the next set.
                        Text(workout.heartRate > 0 ? "♥ \(Int(workout.heartRate))" : "♥ —")
                            .font(.system(size: 17, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundStyle(Palette.heart)
                            .contentTransition(.numericText())
                    }
                }
                .frame(width: 104, height: 104)
                Text("Sigue: \(workout.exercise?.name ?? "") · \(workout.exercise?.format(weight: workout.weight) ?? "") × \(Int(workout.reps))")
                    .font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary).lineLimit(1)
                HStack {
                    Button("+30 s") { workout.addRest(30) }.tint(Palette.strain.opacity(0.5))
                    Button("Saltar") { workout.skipRest() }.tint(Palette.strain)
                        .handGestureShortcut(.primaryAction)
                }
            }
        }
    }
}

struct WorkoutSummaryView: View {
    @EnvironmentObject var workout: WorkoutManager
    let log: WorkoutLog
    @State private var effort: Double = 7

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 5) {
                Text("¡Bien hecho!").font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundStyle(Palette.strain)
                InfoRow(label: "Series", value: "\(log.workingSets.count)")
                InfoRow(label: "Volumen", value: "\(Int(log.volume).grouped) kg")
                InfoRow(label: "Duración", value: "\(log.minutes) min")
                if let k = log.kcal { InfoRow(label: "Calorías", value: "\(Int(k)) kcal") }
                if let h = log.avgHR { InfoRow(label: "FC promedio", value: "\(Int(h)) lpm") }
                Text("¿Qué tan duro estuvo? Gira la corona").font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                Text("\(Int(effort)) / 10")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .focusable()
                    .digitalCrownRotation($effort, from: 1, through: 10, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                Button {
                    workout.save(effort: Int(effort))
                } label: {
                    Text("Guardar").bold().frame(maxWidth: .infinity)
                }
                .tint(Palette.strain)
            }
        }
    }
}
