import Foundation

public enum Muscle: String, Codable, CaseIterable, Sendable {
    case chest, back, shoulders, biceps, triceps, forearms, quads, hamstrings, glutes, calves, abs, traps

    public var label: String {
        switch self {
        case .chest: return "Pecho"
        case .back: return "Espalda"
        case .shoulders: return "Hombro"
        case .biceps: return "Bíceps"
        case .triceps: return "Tríceps"
        case .forearms: return "Antebrazo"
        case .quads: return "Cuádriceps"
        case .hamstrings: return "Femoral"
        case .glutes: return "Glúteo"
        case .calves: return "Pantorrilla"
        case .abs: return "Abdomen"
        case .traps: return "Trapecio"
        }
    }

    /// Hours a muscle typically needs after a hard session.
    var recoveryHours: Double {
        switch self {
        case .quads, .hamstrings, .glutes, .back, .chest: return 72
        case .shoulders, .traps: return 60
        default: return 48
        }
    }

    static func fromHevy(_ s: String) -> Muscle {
        switch s {
        case "chest": return .chest
        case "lats", "upper_back", "lower_back": return .back
        case "shoulders": return .shoulders
        case "biceps": return .biceps
        case "triceps": return .triceps
        case "forearms": return .forearms
        case "quadriceps", "adductors", "abductors": return .quads
        case "hamstrings": return .hamstrings
        case "glutes": return .glutes
        case "calves": return .calves
        case "traps", "neck": return .traps
        default: return .abs
        }
    }
}

public struct Exercise: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let primary: Muscle
    public let secondary: [Muscle]
    /// Smallest sensible jump in kg.
    public let increment: Double
    public let compound: Bool
    /// Barbell exercises get the plate calculator.
    public let barbell: Bool
    /// Hevy's exercise title, to find its template id.
    public let hevyTitle: String?

    public init(id: String, name: String, primary: Muscle, secondary: [Muscle] = [], increment: Double = 2.5,
                compound: Bool = false, barbell: Bool = false, hevyTitle: String? = nil) {
        self.id = id
        self.name = name
        self.primary = primary
        self.secondary = secondary
        self.increment = increment
        self.compound = compound
        self.barbell = barbell
        self.hevyTitle = hevyTitle
    }

    public var restSeconds: Int { compound ? 150 : 90 }
}

public enum ExerciseLibrary {
    public static let all: [Exercise] = [
        // Legs
        Exercise(id: "squat", name: "Sentadilla", primary: .quads, secondary: [.glutes, .hamstrings], compound: true, barbell: true, hevyTitle: "Squat (Barbell)"),
        Exercise(id: "front-squat", name: "Sentadilla frontal", primary: .quads, secondary: [.glutes], compound: true, barbell: true, hevyTitle: "Front Squat"),
        Exercise(id: "hack-squat", name: "Hack squat", primary: .quads, secondary: [.glutes], increment: 5, compound: true, hevyTitle: "Hack Squat (Machine)"),
        Exercise(id: "leg-press", name: "Prensa", primary: .quads, secondary: [.glutes], increment: 10, compound: true, hevyTitle: "Leg Press (Machine)"),
        Exercise(id: "bulgarian", name: "Sentadilla búlgara", primary: .quads, secondary: [.glutes], increment: 2, compound: true, hevyTitle: "Bulgarian Split Squat"),
        Exercise(id: "lunge", name: "Desplantes", primary: .quads, secondary: [.glutes], increment: 2, compound: true, hevyTitle: "Lunge (Dumbbell)"),
        Exercise(id: "leg-ext", name: "Extensión de pierna", primary: .quads, increment: 5, hevyTitle: "Leg Extension (Machine)"),
        Exercise(id: "rdl", name: "Peso muerto rumano", primary: .hamstrings, secondary: [.glutes, .back], compound: true, barbell: true, hevyTitle: "Romanian Deadlift (Barbell)"),
        Exercise(id: "deadlift", name: "Peso muerto", primary: .back, secondary: [.hamstrings, .glutes, .traps], increment: 5, compound: true, barbell: true, hevyTitle: "Deadlift (Barbell)"),
        Exercise(id: "lying-curl", name: "Curl femoral acostado", primary: .hamstrings, increment: 5, hevyTitle: "Lying Leg Curl (Machine)"),
        Exercise(id: "seated-curl", name: "Curl femoral sentado", primary: .hamstrings, increment: 5, hevyTitle: "Seated Leg Curl (Machine)"),
        Exercise(id: "hip-thrust", name: "Hip thrust", primary: .glutes, secondary: [.hamstrings], increment: 5, compound: true, barbell: true, hevyTitle: "Hip Thrust (Barbell)"),
        Exercise(id: "calf-stand", name: "Pantorrilla de pie", primary: .calves, increment: 5, hevyTitle: "Standing Calf Raise (Machine)"),
        Exercise(id: "calf-seat", name: "Pantorrilla sentado", primary: .calves, increment: 5, hevyTitle: "Seated Calf Raise"),
        // Chest
        Exercise(id: "bench", name: "Press de banca", primary: .chest, secondary: [.triceps, .shoulders], compound: true, barbell: true, hevyTitle: "Bench Press (Barbell)"),
        Exercise(id: "incline-db", name: "Press inclinado mancuernas", primary: .chest, secondary: [.shoulders, .triceps], increment: 2, compound: true, hevyTitle: "Incline Bench Press (Dumbbell)"),
        Exercise(id: "incline-bb", name: "Press inclinado barra", primary: .chest, secondary: [.shoulders, .triceps], compound: true, barbell: true, hevyTitle: "Incline Bench Press (Barbell)"),
        Exercise(id: "db-bench", name: "Press banca mancuernas", primary: .chest, secondary: [.triceps], increment: 2, compound: true, hevyTitle: "Bench Press (Dumbbell)"),
        Exercise(id: "chest-press", name: "Press de pecho máquina", primary: .chest, secondary: [.triceps], increment: 5, compound: true, hevyTitle: "Chest Press (Machine)"),
        Exercise(id: "fly-cable", name: "Aperturas en polea", primary: .chest, increment: 2.5, hevyTitle: "Cable Fly Crossovers"),
        Exercise(id: "pec-deck", name: "Pec deck", primary: .chest, increment: 5, hevyTitle: "Butterfly (Pec Deck)"),
        Exercise(id: "dips", name: "Fondos", primary: .chest, secondary: [.triceps], increment: 2.5, compound: true, hevyTitle: "Chest Dip"),
        Exercise(id: "pushup", name: "Lagartijas", primary: .chest, secondary: [.triceps], increment: 0, compound: true, hevyTitle: "Push Up"),
        // Back
        Exercise(id: "pullup", name: "Dominadas", primary: .back, secondary: [.biceps], increment: 2.5, compound: true, hevyTitle: "Pull Up"),
        Exercise(id: "lat-pulldown", name: "Jalón al pecho", primary: .back, secondary: [.biceps], increment: 5, compound: true, hevyTitle: "Lat Pulldown (Cable)"),
        Exercise(id: "bb-row", name: "Remo con barra", primary: .back, secondary: [.biceps, .traps], compound: true, barbell: true, hevyTitle: "Bent Over Row (Barbell)"),
        Exercise(id: "db-row", name: "Remo con mancuerna", primary: .back, secondary: [.biceps], increment: 2, compound: true, hevyTitle: "Dumbbell Row"),
        Exercise(id: "cable-row", name: "Remo sentado en polea", primary: .back, secondary: [.biceps], increment: 5, compound: true, hevyTitle: "Seated Cable Row - V Grip (Cable)"),
        Exercise(id: "chest-row", name: "Remo en máquina", primary: .back, secondary: [.biceps], increment: 5, compound: true, hevyTitle: "Seated Row (Machine)"),
        Exercise(id: "pullover", name: "Pullover en polea", primary: .back, increment: 2.5, hevyTitle: "Straight Arm Lat Pulldown (Cable)"),
        Exercise(id: "shrug", name: "Encogimientos", primary: .traps, increment: 2, hevyTitle: "Shrug (Dumbbell)"),
        // Shoulders
        Exercise(id: "ohp", name: "Press militar", primary: .shoulders, secondary: [.triceps], compound: true, barbell: true, hevyTitle: "Overhead Press (Barbell)"),
        Exercise(id: "db-ohp", name: "Press de hombro mancuernas", primary: .shoulders, secondary: [.triceps], increment: 2, compound: true, hevyTitle: "Shoulder Press (Dumbbell)"),
        Exercise(id: "lateral", name: "Elevaciones laterales", primary: .shoulders, increment: 1, hevyTitle: "Lateral Raise (Dumbbell)"),
        Exercise(id: "cable-lateral", name: "Laterales en polea", primary: .shoulders, increment: 1.25, hevyTitle: "Single Arm Lateral Raise (Cable)"),
        Exercise(id: "rear-delt", name: "Pájaros (deltoide posterior)", primary: .shoulders, secondary: [.traps], increment: 1, hevyTitle: "Rear Delt Reverse Fly (Dumbbell)"),
        Exercise(id: "face-pull", name: "Face pull", primary: .shoulders, secondary: [.traps], increment: 2.5, hevyTitle: "Face Pull"),
        // Arms
        Exercise(id: "bb-curl", name: "Curl con barra", primary: .biceps, secondary: [.forearms], increment: 2.5, barbell: true, hevyTitle: "Bicep Curl (Barbell)"),
        Exercise(id: "db-curl", name: "Curl con mancuernas", primary: .biceps, increment: 1, hevyTitle: "Bicep Curl (Dumbbell)"),
        Exercise(id: "hammer", name: "Curl martillo", primary: .biceps, secondary: [.forearms], increment: 1, hevyTitle: "Hammer Curl (Dumbbell)"),
        Exercise(id: "preacher", name: "Curl predicador", primary: .biceps, increment: 2.5, hevyTitle: "Preacher Curl (Machine)"),
        Exercise(id: "pushdown", name: "Extensión tríceps polea", primary: .triceps, increment: 2.5, hevyTitle: "Triceps Pushdown"),
        Exercise(id: "overhead-ext", name: "Extensión tríceps sobre cabeza", primary: .triceps, increment: 2.5, hevyTitle: "Overhead Triceps Extension (Cable)"),
        Exercise(id: "skullcrusher", name: "Press francés", primary: .triceps, increment: 2.5, hevyTitle: "Skullcrusher (Barbell)"),
        // Core
        Exercise(id: "crunch-cable", name: "Crunch en polea", primary: .abs, increment: 5, hevyTitle: "Cable Crunch"),
        Exercise(id: "leg-raise", name: "Elevación de piernas", primary: .abs, increment: 0, hevyTitle: "Hanging Leg Raise"),
        Exercise(id: "plank", name: "Plancha (segundos)", primary: .abs, increment: 0, hevyTitle: "Plank"),
    ]

    private static let index = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    public static func byId(_ id: String) -> Exercise? { index[id] }

    /// Same primary muscle, compound for compound — for the one-tap swap.
    public static func alternatives(to e: Exercise) -> [Exercise] {
        all.filter { $0.id != e.id && $0.primary == e.primary }
            .sorted { ($0.compound == e.compound ? 0 : 1) < ($1.compound == e.compound ? 0 : 1) }
    }

    public static func search(_ q: String) -> [Exercise] {
        let t = Text.tokens(q)
        guard !t.isEmpty else { return all }
        return all.filter { e in
            let k = Text.tokens(e.name + " " + (e.hevyTitle ?? ""))
            return t.allSatisfy { w in k.contains { $0.hasPrefix(w) } }
        }
    }
}

public struct RoutineExercise: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var exerciseId: String
    public var sets: Int
    public var repMin: Int
    public var repMax: Int
    public var restSeconds: Int?
    public var startWeight: Double?

    public init(id: UUID = UUID(), exerciseId: String, sets: Int, repMin: Int, repMax: Int,
                restSeconds: Int? = nil, startWeight: Double? = nil) {
        self.id = id
        self.exerciseId = exerciseId
        self.sets = sets
        self.repMin = repMin
        self.repMax = repMax
        self.restSeconds = restSeconds
        self.startWeight = startWeight
    }

    public var repText: String { repMin == repMax ? "\(sets)×\(repMin)" : "\(sets)×\(repMin)–\(repMax)" }
}

public struct Routine: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var exercises: [RoutineExercise]
    /// Exercises that are not in the library (from Hevy or typed in).
    public var customExercises: [Exercise]
    public var hevyId: String?

    public init(id: UUID = UUID(), name: String, exercises: [RoutineExercise], customExercises: [Exercise] = [], hevyId: String? = nil) {
        self.id = id
        self.name = name
        self.exercises = exercises
        self.customExercises = customExercises
        self.hevyId = hevyId
    }

    public func exercise(_ id: String) -> Exercise? {
        ExerciseLibrary.byId(id) ?? customExercises.first { $0.id == id }
    }

    public var totalSets: Int { exercises.reduce(0) { $0 + $1.sets } }

    /// ~2 min per set plus rest.
    public var estimatedMinutes: Int {
        exercises.reduce(0) { acc, re in
            let rest = re.restSeconds ?? exercise(re.exerciseId)?.restSeconds ?? 120
            return acc + re.sets * (45 + rest)
        } / 60
    }

    public var muscles: [Muscle] {
        var seen = Set<Muscle>()
        return exercises.compactMap { exercise($0.exerciseId)?.primary }.filter { seen.insert($0).inserted }
    }
}

public enum RoutinePresets {
    static func r(_ id: String, _ sets: Int, _ lo: Int, _ hi: Int) -> RoutineExercise {
        RoutineExercise(exerciseId: id, sets: sets, repMin: lo, repMax: hi)
    }

    public static let upperLower: [Routine] = [
        Routine(name: "Torso A", exercises: [r("bench", 4, 6, 8), r("bb-row", 4, 6, 8), r("incline-db", 3, 8, 12),
                                              r("lat-pulldown", 3, 8, 12), r("lateral", 3, 12, 15), r("pushdown", 2, 10, 15), r("db-curl", 2, 10, 15)]),
        Routine(name: "Pierna A", exercises: [r("squat", 4, 6, 8), r("rdl", 3, 8, 10), r("leg-press", 3, 10, 12),
                                               r("lying-curl", 3, 10, 12), r("calf-stand", 4, 10, 15)]),
        Routine(name: "Torso B", exercises: [r("ohp", 4, 6, 8), r("pullup", 4, 6, 10), r("db-bench", 3, 8, 12),
                                              r("cable-row", 3, 10, 12), r("rear-delt", 3, 12, 15), r("overhead-ext", 2, 10, 15), r("hammer", 2, 10, 15)]),
        Routine(name: "Pierna B", exercises: [r("deadlift", 3, 4, 6), r("hack-squat", 3, 8, 12), r("bulgarian", 3, 8, 10),
                                               r("seated-curl", 3, 10, 12), r("hip-thrust", 3, 8, 12), r("calf-seat", 3, 12, 15)]),
    ]

    public static let pushPullLegs: [Routine] = [
        Routine(name: "Empuje", exercises: [r("bench", 4, 6, 8), r("ohp", 3, 6, 10), r("incline-db", 3, 8, 12),
                                             r("lateral", 4, 12, 15), r("pushdown", 3, 10, 12), r("overhead-ext", 2, 10, 15)]),
        Routine(name: "Jalón", exercises: [r("pullup", 4, 6, 10), r("bb-row", 3, 6, 10), r("cable-row", 3, 10, 12),
                                            r("face-pull", 3, 12, 15), r("bb-curl", 3, 8, 12), r("hammer", 2, 10, 15)]),
        Routine(name: "Pierna", exercises: [r("squat", 4, 6, 8), r("rdl", 3, 8, 10), r("leg-press", 3, 10, 12),
                                             r("leg-ext", 2, 12, 15), r("lying-curl", 3, 10, 12), r("calf-stand", 4, 10, 15)]),
    ]
}

public struct LoggedSet: Codable, Hashable, Sendable {
    public var exerciseId: String
    public var weight: Double
    public var reps: Int
    public var rpe: Double?
    public var date: Date
    public var warmup: Bool

    public init(exerciseId: String, weight: Double, reps: Int, rpe: Double? = nil, date: Date = Date(), warmup: Bool = false) {
        self.exerciseId = exerciseId
        self.weight = weight
        self.reps = reps
        self.rpe = rpe
        self.date = date
        self.warmup = warmup
    }

    public var volume: Double { weight * Double(reps) }
}

public struct WorkoutLog: Codable, Identifiable, Sendable, Hashable {
    public var id: UUID
    public var routineName: String
    public var start: Date
    public var end: Date
    public var sets: [LoggedSet]
    public var avgHR: Double?
    public var kcal: Double?
    /// Session effort 1–10, asked at the end.
    public var effort: Int?
    public var exerciseNames: [String: String]
    public var sentToHevy: Bool

    public init(id: UUID = UUID(), routineName: String, start: Date, end: Date, sets: [LoggedSet], avgHR: Double? = nil,
                kcal: Double? = nil, effort: Int? = nil, exerciseNames: [String: String] = [:], sentToHevy: Bool = false) {
        self.id = id
        self.routineName = routineName
        self.start = start
        self.end = end
        self.sets = sets
        self.avgHR = avgHR
        self.kcal = kcal
        self.effort = effort
        self.exerciseNames = exerciseNames
        self.sentToHevy = sentToHevy
    }

    public var workingSets: [LoggedSet] { sets.filter { !$0.warmup } }
    public var volume: Double { workingSets.reduce(0) { $0 + $1.volume } }
    public var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
}

public struct SetSuggestion: Sendable, Equatable {
    public var sets: Int
    public var weight: Double
    public var reps: Int
    public var note: String?
    /// Same set number last session, for the live comparison ("Última: 80 × 8").
    public var lastTime: [LoggedSet]
}

public enum Progression {
    /// Epley one-rep-max estimate.
    public static func e1RM(weight: Double, reps: Int) -> Double {
        reps <= 1 ? weight : weight * (1 + Double(reps) / 30)
    }

    /// Double progression: hit the top of the rep range on every set at RPE ≤ 8.5 → add weight.
    public static func suggest(for re: RoutineExercise, exercise: Exercise?, history: [LoggedSet],
                               zone: Zone?, calendar: Calendar = .current) -> SetSuggestion {
        let working = history.filter { $0.exerciseId == re.exerciseId && !$0.warmup }.sorted { $0.date < $1.date }
        var sets = re.sets
        var note: String?
        if zone == .red {
            sets = max(1, sets - 1)
            note = "Recuperación baja: una serie menos y sin llegar al fallo"
        }
        guard let lastDay = working.last.map({ calendar.startOfDay(for: $0.date) }) else {
            return SetSuggestion(sets: sets, weight: re.startWeight ?? 0, reps: re.repMin,
                                 note: note ?? "Primera vez: elige un peso con el que te sobren 2 reps", lastTime: [])
        }
        let last = working.filter { calendar.startOfDay(for: $0.date) == lastDay }
        let top = last.map(\.weight).max() ?? 0
        let atTop = last.filter { $0.weight == top }
        let inc = exercise?.increment ?? 2.5
        let easy = atTop.allSatisfy { ($0.rpe ?? 8) <= 8.5 }
        if atTop.count >= re.sets, atTop.allSatisfy({ $0.reps >= re.repMax }), easy, zone != .red, inc > 0 {
            return SetSuggestion(sets: sets, weight: top + inc, reps: re.repMin,
                                 note: note ?? "Sube +\(formatKg(inc)) kg", lastTime: last)
        }
        let minReps = atTop.map(\.reps).min() ?? re.repMin
        let reps = min(re.repMax, max(re.repMin, minReps + 1))
        return SetSuggestion(sets: sets, weight: top, reps: reps, note: note, lastTime: last)
    }

    /// Warm-up ramp for a heavy first set: 50 % × 8, 70 % × 5, 85 % × 3 (rounded to the increment).
    public static func warmups(for weight: Double, exercise: Exercise?) -> [(weight: Double, reps: Int)] {
        guard let e = exercise, e.compound, weight >= 40 else { return [] }
        let inc = e.barbell ? 2.5 : max(e.increment, 1)
        let base = e.barbell ? 20.0 : 0
        let ramp: [(Double, Int)] = [(0.5, 8), (0.7, 5), (0.85, 3)]
        return ramp.map { r -> (weight: Double, reps: Int) in
            (weight: max(base, (weight * r.0 / inc).rounded() * inc), reps: r.1)
        }
    }

    /// Plates per side for a 20 kg bar.
    public static func plates(for weight: Double, bar: Double = 20) -> [Double] {
        var side = max(0, (weight - bar) / 2)
        var out: [Double] = []
        for p in [25, 20, 15, 10, 5, 2.5, 1.25] {
            while side + 0.001 >= p {
                out.append(p)
                side -= p
            }
        }
        return out
    }

    public static func formatKg(_ w: Double) -> String {
        w == w.rounded() ? "\(Int(w))" : String(format: "%.1f", w)
    }

    /// Hard sets per muscle (primary 1, secondary ½) since a date.
    public static func weeklySets(logs: [WorkoutLog], since: Date, lookup: (String) -> Exercise?) -> [Muscle: Double] {
        var out: [Muscle: Double] = [:]
        for log in logs where log.start >= since {
            for s in log.workingSets {
                guard let e = lookup(s.exerciseId) else { continue }
                out[e.primary, default: 0] += 1
                for m in e.secondary { out[m, default: 0] += 0.5 }
            }
        }
        return out
    }
}

/// How fresh each muscle is, 0 (just trained hard) – 100 (fully recovered).
public enum MuscleRecovery {
    public static func freshness(logs: [WorkoutLog], now: Date = Date(), recoveryScore: Double? = nil,
                                 lookup: (String) -> Exercise?) -> [Muscle: Double] {
        var fatigue: [Muscle: Double] = [:]
        let speed = 0.8 + 0.4 * ((recoveryScore ?? 60) / 100)
        for log in logs {
            let hours = now.timeIntervalSince(log.end) / 3600
            guard hours >= 0, hours < 24 * 5 else { continue }
            var setsPerMuscle: [Muscle: Double] = [:]
            for s in log.workingSets {
                guard let e = lookup(s.exerciseId) else { continue }
                setsPerMuscle[e.primary, default: 0] += 1
                for m in e.secondary { setsPerMuscle[m, default: 0] += 0.5 }
            }
            for (m, sets) in setsPerMuscle {
                let load = min(1, sets / 8)
                let remaining = max(0, 1 - hours * speed / m.recoveryHours)
                fatigue[m, default: 0] += load * remaining
            }
        }
        return Dictionary(uniqueKeysWithValues: Muscle.allCases.map { ($0, 100 * (1 - min(1, fatigue[$0] ?? 0))) })
    }
}

/// Turns pasted text like "Sentadilla 4x8 80kg" into a routine.
public enum RoutineTextParser {
    public static func parse(_ text: String, name: String = "Mi rutina") -> Routine {
        var exercises: [RoutineExercise] = []
        var custom: [Exercise] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = String(raw).trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let pattern = #"(\d+)\s*[x×]\s*(\d+)(?:\s*[-–a]\s*(\d+))?"#
            guard let re = try? NSRegularExpression(pattern: pattern),
                  let m = re.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let r1 = Range(m.range(at: 1), in: line), let r2 = Range(m.range(at: 2), in: line),
                  let sets = Int(line[r1]), let lo = Int(line[r2]) else { continue }
            var hi = lo
            if let r3 = Range(m.range(at: 3), in: line), let v = Int(line[r3]) { hi = v }
            var weight: Double?
            if let wre = try? NSRegularExpression(pattern: #"(\d+(?:[.,]\d+)?)\s*(kg|kilos?)"#, options: .caseInsensitive),
               let wm = wre.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
               let wr = Range(wm.range(at: 1), in: line) {
                weight = Double(line[wr].replacingOccurrences(of: ",", with: "."))
            }
            let namePart = String(line[..<r1.lowerBound]).trimmingCharacters(in: CharacterSet(charactersIn: " -:•*\t"))
            let id: String
            if let found = ExerciseLibrary.search(namePart).first, !namePart.isEmpty {
                id = found.id
            } else {
                id = "custom:" + Text.fold(namePart).replacingOccurrences(of: " ", with: "-")
                if !custom.contains(where: { $0.id == id }) {
                    custom.append(Exercise(id: id, name: namePart.isEmpty ? "Ejercicio" : namePart, primary: .abs))
                }
            }
            exercises.append(RoutineExercise(exerciseId: id, sets: sets, repMin: min(lo, hi), repMax: max(lo, hi), startWeight: weight))
        }
        return Routine(name: name, exercises: exercises, customExercises: custom)
    }
}
