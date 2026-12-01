import Foundation
import HealthKit
import WatchKit
import PulsoCore

/// Runs a strength workout: HealthKit session (live HR, calories, rings) + set logging + rest timer.
@MainActor
final class WorkoutManager: NSObject, ObservableObject {
    @Published var isActive = false
    @Published var routine: Routine?
    @Published var exerciseIndex = 0
    @Published var setNumber = 1
    @Published var weight: Double = 0
    @Published var reps: Double = 8
    @Published var logged: [LoggedSet] = []
    @Published var suggestion: SetSuggestion?
    @Published var heartRate: Double = 0
    @Published var activeKcal: Double = 0
    @Published var restEnd: Date?
    @Published var restTotal: TimeInterval = 0
    @Published var finished: WorkoutLog?

    private(set) var start = Date()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var hrSum = 0.0
    private var hrCount = 0.0
    private var restTimer: Timer?

    private var store: AppStore { AppStore.shared }

    var current: RoutineExercise? {
        guard let r = routine, exerciseIndex < r.exercises.count else { return nil }
        return r.exercises[exerciseIndex]
    }

    var exercise: Exercise? { current.flatMap { routine?.exercise($0.exerciseId) ?? store.exercise($0.exerciseId) } }
    var plannedSets: Int { suggestion?.sets ?? current?.sets ?? 3 }
    var resting: Bool { restEnd != nil }

    /// Same set last time, for the live comparison.
    var lastTimeText: String? {
        guard let last = suggestion?.lastTime, !last.isEmpty else { return nil }
        let s = last[min(setNumber - 1, last.count - 1)]
        if s.unit == .seconds { return "Última: \(s.reps) s" }
        return "Última: \(Progression.formatKg(s.weight))×\(s.reps)"
    }

    // MARK: Flow

    func begin(_ r: Routine) async {
        routine = r
        exerciseIndex = 0
        setNumber = 1
        logged = []
        finished = nil
        hrSum = 0; hrCount = 0; heartRate = 0; activeKcal = 0
        loadSuggestion()
        start = Date()
        isActive = true   // show the logger right away; HealthKit catches up

        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        do {
            let session = try HKWorkoutSession(healthStore: HK.store, configuration: config)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: HK.store, workoutConfiguration: config)
            session.delegate = self
            builder.delegate = self
            self.session = session
            self.builder = builder
            session.startActivity(with: start)
            try await builder.beginCollection(at: start)
        } catch {
            store.lastError = "Sin sesión de Salud: \(error.localizedDescription)"
        }
    }

    func loadSuggestion() {
        guard let re = current else { suggestion = nil; return }
        let s = Progression.suggest(for: re, exercise: exercise, history: store.allSets + logged, zone: store.snapshot?.zone)
        suggestion = s
        weight = s.weight
        reps = Double(s.reps)
    }

    func completeSet() {
        guard let re = current else { return }
        logged.append(LoggedSet(exerciseId: re.exerciseId, weight: exercise?.usesWeight == false ? 0 : weight,
                                reps: Int(reps.rounded()), unit: exercise?.load))
        WKInterfaceDevice.current().play(.success)
        let rest = TimeInterval(re.restSeconds ?? exercise?.restSeconds ?? 120)
        if setNumber < plannedSets {
            setNumber += 1
            startRest(rest)
        } else {
            nextExercise(rest: rest)
        }
    }

    func addSet() { suggestion?.sets += 1 }

    func nextExercise(rest: TimeInterval? = nil) {
        guard let r = routine else { return }
        if exerciseIndex + 1 < r.exercises.count {
            exerciseIndex += 1
            setNumber = 1
            loadSuggestion()
            if let rest, store.state.restTimerEnabled { startRest(rest) }
        } else {
            Task { await end() }
        }
    }

    /// One-tap swap for this session only (busy machine, discomfort…).
    func swap(to e: Exercise) {
        guard var r = routine, exerciseIndex < r.exercises.count else { return }
        r.exercises[exerciseIndex].exerciseId = e.id
        if ExerciseLibrary.byId(e.id) == nil, !r.customExercises.contains(e) { r.customExercises.append(e) }
        routine = r
        setNumber = 1
        loadSuggestion()
    }

    func startRest(_ seconds: TimeInterval) {
        guard store.state.restTimerEnabled else { return }
        restTotal = seconds
        restEnd = Date().addingTimeInterval(seconds)
        scheduleRestTimer()
    }

    func addRest(_ seconds: TimeInterval) {
        guard let end = restEnd else { return }
        restEnd = end.addingTimeInterval(seconds)
        restTotal += seconds
        scheduleRestTimer()
    }

    func skipRest() {
        restTimer?.invalidate()
        restEnd = nil
    }

    private func scheduleRestTimer() {
        restTimer?.invalidate()
        guard let end = restEnd else { return }
        restTimer = Timer.scheduledTimer(withTimeInterval: max(0, end.timeIntervalSinceNow), repeats: false) { [weak self] _ in
            Task { @MainActor in
                WKInterfaceDevice.current().play(.stop)
                self?.restEnd = nil
            }
        }
    }

    func end() async {
        restTimer?.invalidate()
        restEnd = nil
        let endDate = Date()
        session?.end()
        if let builder {
            do {
                try await builder.endCollection(at: endDate)
                if logged.isEmpty {
                    builder.discardWorkout()
                } else {
                    try await builder.addMetadata([HKMetadataKeyWorkoutBrandName: "Pulso · \(routine?.name ?? "Gym")"])
                    _ = try await builder.finishWorkout()
                }
            } catch {
                store.lastError = "No se guardó en Salud: \(error.localizedDescription)"
            }
        }
        session = nil
        builder = nil
        guard !logged.isEmpty else { isActive = false; return }
        var names: [String: String] = [:]
        for s in logged { names[s.exerciseId] = routine?.exercise(s.exerciseId)?.name ?? store.exercise(s.exerciseId)?.name }
        finished = WorkoutLog(routineName: routine?.name ?? "Gym", start: start, end: endDate, sets: logged,
                              avgHR: hrCount > 0 ? hrSum / hrCount : nil, kcal: activeKcal > 0 ? activeKcal : nil,
                              exerciseNames: names)
    }

    func save(effort: Int) {
        guard var log = finished else { isActive = false; return }
        log.effort = effort
        store.finish(log)
        finished = nil
        isActive = false
        Task { await store.refresh() }
    }

    func cancel() async {
        logged = []
        await end()
        isActive = false
    }

    // MARK: Heart-rate zone

    var zoneColor: (name: String, level: Int) {
        let maxHR = Strain.maxHR(age: store.state.profile.age, observed: nil)
        let pct = heartRate / maxHR
        switch pct {
        case ..<0.6: return ("Z1", 1)
        case ..<0.7: return ("Z2", 2)
        case ..<0.8: return ("Z3", 3)
        case ..<0.9: return ("Z4", 4)
        default: return ("Z5", 5)
        }
    }
}

extension WorkoutManager: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in self.store.lastError = error.localizedDescription }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let hr = workoutBuilder.statistics(for: HKQuantityType(.heartRate))?.mostRecentQuantity()?.doubleValue(for: HK.bpm)
        let kcal = workoutBuilder.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: HK.kcal)
        Task { @MainActor in
            if let hr {
                self.heartRate = hr
                self.hrSum += hr
                self.hrCount += 1
            }
            if let kcal { self.activeKcal = kcal }
        }
    }
}
