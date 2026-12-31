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

/// How an exercise is loaded and logged.
public enum LoadKind: String, Codable, Sendable {
    case kg, lb
    /// Body weight; the number is optional extra weight in kg.
    case bodyweight
    /// Held for time; "reps" are seconds.
    case seconds

    public var unit: String {
        switch self {
        case .kg: return "kg"
        case .lb: return "lb"
        case .bodyweight: return "kg extra"
        case .seconds: return "s"
        }
    }

    public var toKg: Double { self == .lb ? 0.453592 : 1 }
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
    public let load: LoadKind
    /// Weight can't go up easily (fixed dumbbells, body weight): progress with reps, tempo, range, then load.
    public let limited: Bool
    /// Sessions in a row at the top of the range before adding weight (2 on a weight stack).
    public let topSessions: Int
    /// Short technique tip shown while logging.
    public let cue: String?

    public init(id: String, name: String, primary: Muscle, secondary: [Muscle] = [], increment: Double = 2.5,
                compound: Bool = false, barbell: Bool = false, hevyTitle: String? = nil,
                load: LoadKind = .kg, limited: Bool = false, topSessions: Int = 1, cue: String? = nil) {
        self.id = id
        self.name = name
        self.primary = primary
        self.secondary = secondary
        self.increment = increment
        self.compound = compound
        self.barbell = barbell
        self.hevyTitle = hevyTitle
        self.load = load
        self.limited = limited || load == .seconds
        self.topSessions = max(1, topSessions)
        self.cue = cue
    }

    public var usesWeight: Bool { load != .seconds }

    /// "90 lb", "+5 kg", "peso corporal"
    public func format(weight: Double) -> String {
        switch load {
        case .seconds: return ""
        case .bodyweight: return weight > 0 ? "+\(Progression.formatKg(weight)) kg" : "peso corporal"
        default: return "\(Progression.formatKg(weight)) \(load.unit)"
        }
    }

    public var repsUnit: String { load == .seconds ? "s" : "reps" }

    public var restSeconds: Int { compound ? 150 : 90 }
}

public enum ExerciseLibrary {
    public static let all: [Exercise] = [
        // Home gym (Marcy stack in lb, dumbbells, pull-up bar, low/high pulley)
        Exercise(id: "m-chest-press", name: "Press de pecho (Marcy)", primary: .chest, secondary: [.triceps, .shoulders], increment: 10, compound: true,
                 hevyTitle: "Chest Press (Machine)", load: .lb, topSessions: 2,
                 cue: "Codos a 45°, omóplatos pegados al respaldo. Baja en 2 s y empuja fuerte."),
        Exercise(id: "m-pike", name: "Lagartija pica con pies elevados", primary: .shoulders, secondary: [.triceps], increment: 5, compound: true,
                 hevyTitle: "Pike Pushup", load: .bodyweight, limited: true,
                 cue: "Pies en una silla, cadera en V. Coronilla al piso entre las manos y empuja. Pie más alto = más difícil."),
        Exercise(id: "m-pecdeck", name: "Peck-deck", primary: .chest, increment: 10, hevyTitle: "Butterfly (Pec Deck)", load: .lb, topSessions: 2,
                 cue: "Espalda pegada. Junta con el pecho, aprieta 1 s y regresa en 3."),
        Exercise(id: "m-lat-wide", name: "Jalón al pecho, barra ancha", primary: .back, secondary: [.biceps], increment: 10, compound: true,
                 hevyTitle: "Lat Pulldown (Cable)", load: .lb, topSessions: 2,
                 cue: "Primero baja los hombros, luego dobla codos. Barra al pecho alto. Si te meces, es mucho peso."),
        Exercise(id: "m-tri-rope", name: "Extensión de tríceps con cuerda", primary: .triceps, increment: 10, hevyTitle: "Triceps Rope Pushdown", load: .lb, topSessions: 2,
                 cue: "Codos pegados y fijos. Separa la cuerda al final. Llega a 15 en las tres series antes de subir."),
        Exercise(id: "m-lateral", name: "Elevación lateral con mancuerna", primary: .shoulders, increment: 5, hevyTitle: "Lateral Raise (Dumbbell)", load: .lb, limited: true,
                 cue: "Hasta la altura del hombro, levantando con el codo. Baja en 3 s."),
        Exercise(id: "m-bulgarian", name: "Sentadilla búlgara con mancuernas", primary: .quads, secondary: [.glutes], increment: 5, compound: true,
                 hevyTitle: "Bulgarian Split Squat", load: .lb, limited: true,
                 cue: "Pie de atrás en el asiento de la Marcy, 80 % del peso adelante. Anota UNA mancuerna. Por pierna."),
        Exercise(id: "m-leg-ext", name: "Extensión de pierna (Marcy)", primary: .quads, increment: 10, hevyTitle: "Leg Extension (Machine)", load: .lb, topSessions: 2,
                 cue: "Sube en 1 s, aprieta arriba, baja en 3. Sin azotar las placas."),
        Exercise(id: "m-sl-rdl", name: "Peso muerto rumano a una pierna", primary: .hamstrings, secondary: [.glutes], increment: 5,
                 hevyTitle: "Single Leg Romanian Deadlift (Dumbbell)", load: .lb, limited: true,
                 cue: "Mancuerna en la mano contraria. Cadera atrás hasta sentir el femoral, espalda plana. Por pierna."),
        Exercise(id: "m-leg-curl", name: "Curl femoral (Marcy)", primary: .hamstrings, increment: 10, hevyTitle: "Lying Leg Curl (Machine)", load: .lb, topSessions: 2,
                 cue: "Cadera pegada al pad. Lento en las dos direcciones. Si se te entume la pierna, para y cámbialo por el curl deslizante."),
        Exercise(id: "m-calf", name: "Pantorrilla a una pierna en escalón", primary: .calves, increment: 5, hevyTitle: "Single Leg Standing Calf Raise", load: .lb, limited: true,
                 cue: "Talón colgando, estira abajo, sube y pausa 1 s. Mancuerna cuando sea fácil. Por pierna."),
        Exercise(id: "m-plank", name: "Plancha", primary: .abs, increment: 0, hevyTitle: "Plank", load: .seconds,
                 cue: "Codos bajo hombros, pompas apretadas. Si la cadera se hunde, se acabó la serie."),
        Exercise(id: "m-pullup", name: "Dominadas", primary: .back, secondary: [.biceps], increment: 2.5, compound: true, hevyTitle: "Pull Up", load: .bodyweight, limited: true,
                 cue: "Rango completo, sin patada. Con 8 limpias en la primera serie, cuélgate peso con el cinturón."),
        Exercise(id: "m-cable-row", name: "Remo en polea baja", primary: .back, secondary: [.biceps], increment: 10, compound: true,
                 hevyTitle: "Seated Cable Row - V Grip (Cable)", load: .lb, topSessions: 2,
                 cue: "Pecho arriba, jala al ombligo con codos pegados y aprieta omóplatos 1 s."),
        Exercise(id: "m-1arm-row", name: "Remo a una mano en polea baja", primary: .back, secondary: [.biceps], increment: 10,
                 hevyTitle: "Single Arm Cable Row", load: .lb, topSessions: 2,
                 cue: "Estira al frente dejando ir el omóplato y jala a la cadera, sin girar. Por brazo."),
        Exercise(id: "m-facepull", name: "Face pull con cuerda", primary: .shoulders, secondary: [.traps], increment: 10, hevyTitle: "Face Pull", load: .lb, topSessions: 2,
                 cue: "Polea alta. Jala a la frente abriendo las manos, codos altos. Siempre ligero."),
        Exercise(id: "m-preacher", name: "Curl en pad predicador", primary: .biceps, increment: 10, hevyTitle: "Preacher Curl (Machine)", load: .lb, topSessions: 2,
                 cue: "Barra en polea baja, brazos en el pad. Baja en 2 s hasta casi estirar."),
        Exercise(id: "m-hammer", name: "Curl martillo con mancuernas", primary: .biceps, secondary: [.forearms], increment: 5, hevyTitle: "Hammer Curl (Dumbbell)", load: .lb, limited: true,
                 cue: "Palmas enfrentadas, codos al costado, sin balancear."),
        Exercise(id: "m-lunge", name: "Zancadas caminando con mancuernas", primary: .quads, secondary: [.glutes], increment: 5, compound: true,
                 hevyTitle: "Walking Lunge (Dumbbell)", load: .lb, limited: true,
                 cue: "Paso largo, rodilla casi al piso, torso vertical. Anota UNA mancuerna. Por pierna."),
        Exercise(id: "m-stepup", name: "Subidas al banco (step-up)", primary: .quads, secondary: [.glutes], increment: 5, compound: true, hevyTitle: "Step Up", load: .lb, limited: true,
                 cue: "Escalón a la rodilla. Sube solo con la pierna de arriba y baja en 3 s. Por pierna."),
        Exercise(id: "m-standing-curl", name: "Curl femoral de pie con tobillera", primary: .hamstrings, increment: 10, hevyTitle: "Standing Leg Curls", load: .lb, topSessions: 2,
                 cue: "Tobillera en polea baja, talón a la pompa, el muslo no se mueve. Por pierna. Si se te entume, para y cámbialo por el curl deslizante."),
        Exercise(id: "m-glute-bridge", name: "Puente de glúteo a una pierna", primary: .glutes, secondary: [.hamstrings], increment: 5, hevyTitle: "Single Leg Glute Bridge", load: .bodyweight, limited: true,
                 cue: "Espalda alta en el banco, una pierna arriba. Aprieta la pompa 1 s. Por pierna."),
        Exercise(id: "m-leg-raise", name: "Elevación de piernas colgado", primary: .abs, increment: 0, hevyTitle: "Hanging Leg Raise", load: .bodyweight, limited: true,
                 cue: "Sube con el abdomen, sin columpiarte. Rodillas dobladas al principio."),
        Exercise(id: "m-cable-curl", name: "Curl en polea baja con barra", primary: .biceps, increment: 10, hevyTitle: "Bicep Curl (Cable)", load: .lb, topSessions: 2,
                 cue: "Tensión todo el recorrido. Codos fijos al costado."),
        Exercise(id: "m-rear-fly", name: "Pájaros con mancuernas", primary: .shoulders, secondary: [.traps], increment: 5,
                 hevyTitle: "Rear Delt Reverse Fly (Dumbbell)", load: .lb, limited: true,
                 cue: "Inclínate al frente con la espalda plana o el pecho apoyado en el banco. Abre con codos suaves y aprieta atrás del hombro. Ligero y lento."),
        Exercise(id: "m-overhead-tri", name: "Extensión de tríceps sobre la cabeza", primary: .triceps, increment: 10,
                 hevyTitle: "Overhead Triceps Extension (Cable)", load: .lb, topSessions: 2,
                 cue: "Cuerda en la polea de ARRIBA. De espaldas, da un paso o dos al frente e inclínate. Codos junto a la cabeza y fijos; estira al frente y regresa lento."),
        Exercise(id: "m-military", name: "Press militar", primary: .shoulders, secondary: [.triceps], increment: 10, compound: true,
                 hevyTitle: "Overhead Press (Barbell)", load: .lb,
                 cue: "De pie, abdomen y pompas apretados. De la clavícula hasta arriba sin arquear la espalda. Pesado, pero guarda 1–2 reps."),
        Exercise(id: "m-cable-rdl", name: "Peso muerto rumano en polea baja", primary: .hamstrings, secondary: [.glutes, .back], increment: 10, compound: true,
                 hevyTitle: "Romanian Deadlift (Barbell)", load: .lb, topSessions: 2,
                 cue: "Barra o cuerda en la polea baja, viendo a la máquina. Rodillas casi fijas, cadera atrás en 3 s hasta sentir el femoral. Espalda plana."),
        Exercise(id: "m-slider-curl", name: "Curl femoral deslizante en el piso", primary: .hamstrings, secondary: [.glutes], increment: 0,
                 load: .bodyweight, limited: true,
                 cue: "Boca arriba en el piso liso, talones en calcetines o un trapo, cadera arriba. Estira en 4 s y jala. Si no sale, haz solo la bajada."),
        Exercise(id: "m-cable-squat", name: "Sentadilla frontal en polea baja", primary: .quads, secondary: [.glutes], increment: 10, compound: true,
                 hevyTitle: "Goblet Squat", load: .lb, topSessions: 2,
                 cue: "Cuerda en la polea baja, viendo a la máquina. Un paso atrás, manos pegadas al pecho, baja en 3 s con el torso derecho."),
        Exercise(id: "m-pull-through", name: "Jalón entre las piernas en polea baja", primary: .glutes, secondary: [.hamstrings], increment: 10, compound: true,
                 hevyTitle: "Cable Pull Through", load: .lb, topSessions: 2,
                 cue: "De espaldas a la polea baja, cuerda entre las piernas. Cadera atrás y luego al frente; aprieta la pompa 1 s."),
        Exercise(id: "m-lying-tri", name: "Extensión de tríceps acostado", primary: .triceps, increment: 5, hevyTitle: "Skullcrusher (Dumbbell)", load: .lb, limited: true,
                 cue: "En el piso, una mancuerna por mano. Codos un poco hacia atrás y fijos; baja en 3 s a los lados de la cabeza. Anota UNA mancuerna."),
        Exercise(id: "m-1arm-pushdown", name: "Jalón de tríceps a una mano", primary: .triceps, increment: 10, hevyTitle: "Single Arm Triceps Pushdown (Cable)", load: .lb, topSessions: 2,
                 cue: "Un maneral en la polea de arriba. Codo pegado a la costilla; estira completo y regresa lento. Por brazo."),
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
        let same = all.filter { $0.id != e.id && $0.primary == e.primary }
        // Training at home: only offer what the home gym can do when there is something.
        let home = same.filter { $0.id.hasPrefix("m-") }
        let pool = e.id.hasPrefix("m-") && !home.isEmpty ? home : same
        return pool.sorted { ($0.compound == e.compound ? 0 : 1) < ($1.compound == e.compound ? 0 : 1) }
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
    /// Calendar weekdays (1 = domingo … 7 = sábado). Empty = the routine rotates in order.
    public var weekdays: [Int]
    public var note: String?

    public init(id: UUID = UUID(), name: String, exercises: [RoutineExercise], customExercises: [Exercise] = [], hevyId: String? = nil,
                weekdays: [Int] = [], note: String? = nil) {
        self.id = id
        self.name = name
        self.exercises = exercises
        self.customExercises = customExercises
        self.hevyId = hevyId
        self.weekdays = weekdays
        self.note = note
    }

    enum CodingKeys: String, CodingKey { case id, name, exercises, customExercises, hevyId, weekdays, note }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        exercises = try c.decode([RoutineExercise].self, forKey: .exercises)
        customExercises = try c.decodeIfPresent([Exercise].self, forKey: .customExercises) ?? []
        hevyId = try c.decodeIfPresent(String.self, forKey: .hevyId)
        weekdays = try c.decodeIfPresent([Int].self, forKey: .weekdays) ?? []
        note = try c.decodeIfPresent(String.self, forKey: .note)
    }

    public static let weekdayNames = ["", "Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb"]

    /// For days without energy: the first three exercises, two sets each (~20 min). Half a workout counts.
    public var short: Routine {
        var r = self
        r.id = UUID()
        r.name = name + " · corta"
        r.exercises = Array(exercises.prefix(3)).map { e in
            var c = e
            c.sets = min(2, e.sets)
            return c
        }
        r.note = "~20 min · 3 ejercicios, 2 series"
        return r
    }
    public var weekdayText: String { weekdays.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.map { Routine.weekdayNames[$0] }.joined(separator: " · ") }

    /// Today's routine: by weekday when the plan has days, otherwise the next one in rotation. nil = rest day.
    public static func forToday(_ routines: [Routine], next: Int, date: Date = Date(), calendar: Calendar = .current) -> Routine? {
        guard !routines.isEmpty else { return nil }
        if routines.contains(where: { !$0.weekdays.isEmpty }) {
            let wd = calendar.component(.weekday, from: date)
            return routines.first { $0.weekdays.contains(wd) }
        }
        return routines[next % routines.count]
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
    static func r(_ id: String, _ sets: Int, _ lo: Int, _ hi: Int, rest: Int? = nil, start: Double? = nil) -> RoutineExercise {
        RoutineExercise(exerciseId: id, sets: sets, repMin: lo, repMax: hi, restSeconds: rest, startWeight: start)
    }

    /// Álvaro's 5-day home plan (Marcy stack, two 15 lb dumbbells, pull-up bar). Lun · Mar · Jue · Sáb · Dom.
    /// v3: Sunday no longer repeats Monday's muscles, heavier main lifts, low-pulley leg work, no curls that press on the leg.
    public static let alvaro: [Routine] = [
        Routine(name: "Torso A · Empuje", exercises: [
            r("m-chest-press", 4, 6, 8, rest: 120, start: 90), r("m-military", 4, 5, 8, rest: 120), r("m-pecdeck", 3, 10, 12, rest: 90),
            r("m-lat-wide", 3, 8, 12, rest: 90), r("m-tri-rope", 4, 10, 15, rest: 60), r("m-lateral", 3, 12, 15, rest: 60, start: 15),
        ], weekdays: [2], note: "~50 min · fuerza en press, luego hombro y tríceps"),
        Routine(name: "Pierna A", exercises: [
            r("m-bulgarian", 4, 8, 12, rest: 120), r("m-cable-rdl", 4, 8, 12, rest: 120), r("m-leg-ext", 4, 10, 15, rest: 90),
            r("m-slider-curl", 3, 6, 12, rest: 90), r("m-calf", 4, 15, 20, rest: 60), r("m-plank", 3, 30, 60, rest: 60),
        ], weekdays: [3], note: "~55 min · tu día prioritario"),
        Routine(name: "Torso B · Espalda y pecho", exercises: [
            r("m-pullup", 4, 5, 8, rest: 120), r("m-cable-row", 4, 8, 12, rest: 120), r("m-chest-press", 3, 8, 12, rest: 120, start: 90),
            r("m-hammer", 3, 10, 12, rest: 60), r("m-lying-tri", 3, 10, 15, rest: 60, start: 15), r("m-lateral", 3, 12, 15, rest: 60, start: 15),
        ], weekdays: [5], note: "~50 min · si andas sin pila, deja los últimos dos"),
        Routine(name: "Pierna B", exercises: [
            r("m-cable-squat", 4, 8, 12, rest: 120), r("m-lunge", 4, 8, 12, rest: 120), r("m-slider-curl", 4, 6, 12, rest: 90),
            r("m-glute-bridge", 3, 12, 15, rest: 60), r("m-calf", 4, 15, 20, rest: 60), r("m-leg-raise", 3, 8, 12, rest: 60),
        ], weekdays: [7], note: "~50 min · sentadilla pesada en la polea"),
        Routine(name: "Domingo corto · Brazo y core", exercises: [
            r("m-1arm-row", 3, 10, 12, rest: 90), r("m-preacher", 3, 10, 12, rest: 60), r("m-hammer", 3, 10, 12, rest: 60),
            r("m-facepull", 3, 12, 15, rest: 60), r("m-plank", 3, 30, 60, rest: 60),
        ], weekdays: [1], note: "~30 min · llegas fresco al lunes"),
    ]

    /// Bump when the suggested plan changes; saved routines are upgraded in place.
    public static let planVersion = 3

    /// Applies plan improvements to routines the user already has, keeping their weights and edits.
    /// v2: no reverse peck-deck (the Marcy can't), chest twice a week, more hamstring, calf and triceps work.
    public static func upgrade(_ routines: [Routine], from version: Int) -> [Routine] {
        var out = routines
        if version < 2 { out = upgradeToV2(out) }
        if version < 3 { out = upgradeToV3(out) }
        return out
    }

    /// What each day had in v2, to tell the plan's exercises from the ones the user added.
    static let v2Exercises: [String: Set<String>] = [
        "Torso A": ["m-chest-press", "m-pike", "m-pecdeck", "m-lat-wide", "m-tri-rope", "m-lateral"],
        "Pierna A": ["m-bulgarian", "m-leg-ext", "m-sl-rdl", "m-leg-curl", "m-calf", "m-plank"],
        "Torso B": ["m-pullup", "m-cable-row", "m-1arm-row", "m-facepull", "m-preacher", "m-hammer"],
        "Pierna B": ["m-lunge", "m-stepup", "m-standing-curl", "m-calf", "m-glute-bridge", "m-leg-raise"],
        "Domingo": ["m-chest-press", "m-lateral", "m-rear-fly", "m-overhead-tri", "m-hammer", "m-leg-raise"],
    ]

    /// v3 rearranges the whole week. Start weights, days and exercises the user added survive;
    /// a military press they already log keeps its own id, and so its history.
    static func upgradeToV3(_ routines: [Routine]) -> [Routine] {
        func isHome(_ r: Routine) -> Bool { r.exercises.contains { $0.exerciseId.hasPrefix("m-") } }
        var weights: [String: Double] = [:]
        for e in routines.filter(isHome).flatMap(\.exercises) {
            if let w = e.startWeight { weights[e.exerciseId] = max(w, weights[e.exerciseId] ?? 0) }
        }
        return routines.map { routine in
            guard isHome(routine), let day = v2Exercises.keys.first(where: { routine.name.hasPrefix($0) }),
                  let plan = alvaro.first(where: { $0.name.hasPrefix(day) }) else { return routine }
            var r = routine
            let planned = Set(plan.exercises.map(\.exerciseId))
            var added = routine.exercises.filter { !v2Exercises[day]!.contains($0.exerciseId) && !planned.contains($0.exerciseId) }
            let press = added.first {
                ["ohp", "db-ohp"].contains($0.exerciseId) || (routine.exercise($0.exerciseId)?.name.lowercased().contains("militar") ?? false)
            }
            r.exercises = plan.exercises.map { e in
                var c = e
                if e.exerciseId == "m-military", let press {
                    c.exerciseId = press.exerciseId
                    added.removeAll { $0.exerciseId == press.exerciseId }
                }
                c.startWeight = weights[c.exerciseId] ?? e.startWeight
                return c
            } + added
            r.name = plan.name
            r.note = plan.note
            return r
        }
    }

    static func upgradeToV2(_ routines: [Routine]) -> [Routine] {
        return routines.map { routine in
            var r = routine
            func index(_ id: String) -> Int? { r.exercises.firstIndex { $0.exerciseId == id } }
            if let i = index("m-reverse-pec") { r.exercises[i].exerciseId = "m-rear-fly" }
            if r.name.hasPrefix("Torso A"), let i = index("m-tri-rope") { r.exercises[i].sets = max(4, r.exercises[i].sets) }
            if r.name.hasPrefix("Pierna A") {
                if let i = index("m-leg-curl") { r.exercises[i].sets = max(4, r.exercises[i].sets) }
                if let i = index("m-calf") { r.exercises[i].sets = max(4, r.exercises[i].sets) }
            }
            if r.name.hasPrefix("Pierna B") {
                if let i = index("m-standing-curl") { r.exercises[i].sets = max(4, r.exercises[i].sets) }
                if index("m-calf") == nil, let i = index("m-leg-ext") {
                    r.exercises[i] = RoutineExercise(exerciseId: "m-calf", sets: 4, repMin: 15, repMax: 20, restSeconds: 60)
                }
            }
            if r.name.hasPrefix("Domingo") {
                if index("m-overhead-tri") == nil, let i = index("m-cable-curl") {
                    r.exercises[i] = RoutineExercise(exerciseId: "m-overhead-tri", sets: 4, repMin: 10, repMax: 15, restSeconds: 60)
                }
                if index("m-chest-press") == nil {
                    r.exercises.insert(RoutineExercise(exerciseId: "m-chest-press", sets: 3, repMin: 8, repMax: 12, restSeconds: 90), at: 0)
                }
            }
            return r
        }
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
    /// Unit the weight was logged in (lb on the Marcy stack). nil = kg.
    public var unit: LoadKind?

    public init(exerciseId: String, weight: Double, reps: Int, rpe: Double? = nil, date: Date = Date(), warmup: Bool = false,
                unit: LoadKind? = nil) {
        self.exerciseId = exerciseId
        self.weight = weight
        self.reps = reps
        self.rpe = rpe
        self.date = date
        self.warmup = warmup
        self.unit = unit
    }

    public var weightKg: Double { weight * (unit ?? .kg).toKg }

    /// Volume in kg; timed sets don't count.
    public var volume: Double { unit == .seconds ? 0 : weightKg * Double(reps) }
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
        let inc = exercise?.increment ?? 2.5
        let unit = exercise?.load.unit ?? "kg"

        // A session "maxes out" when every working set at the top weight reached the top of the range.
        func maxedOut(_ day: [LoggedSet]) -> Bool {
            let w = day.map(\.weight).max() ?? 0
            let atTop = day.filter { $0.weight == w }
            return atTop.count >= re.sets && atTop.allSatisfy { $0.reps >= re.repMax && ($0.rpe ?? 8) <= 8.5 }
        }
        let days = Dictionary(grouping: working) { calendar.startOfDay(for: $0.date) }.sorted { $0.key > $1.key }.map(\.value)
        let needed = exercise?.topSessions ?? 1
        let streak = days.prefix(needed).filter { maxedOut($0) && ($0.map(\.weight).max() ?? 0) == top }.count

        if streak >= needed, zone != .red {
            if exercise?.limited == true || inc <= 0 {
                // Fixed dumbbells / body weight: harder before heavier.
                let steps = exercise?.load == .seconds
                    ? "Tope: sube a la siguiente variante o +10 s."
                    : "Tope logrado. Siguiente: baja en 4 s, luego más rango, luego a una pierna, luego mochila (1 L = 1 kg)."
                return SetSuggestion(sets: sets, weight: top, reps: re.repMax, note: note ?? steps, lastTime: last)
            }
            return SetSuggestion(sets: sets, weight: top + inc, reps: re.repMin,
                                 note: note ?? "Sube +\(formatKg(inc)) \(unit). Te van a salir menos reps: es normal.", lastTime: last)
        }
        let atTop = last.filter { $0.weight == top }
        let minReps = atTop.map(\.reps).min() ?? re.repMin
        let reps = min(re.repMax, max(re.repMin, minReps + 1))
        if needed > 1, maxedOut(last), zone != .red {
            return SetSuggestion(sets: sets, weight: top, reps: re.repMax,
                                 note: note ?? "Tope una vez: repítelo hoy y la próxima subes +\(formatKg(inc)) \(unit).", lastTime: last)
        }
        return SetSuggestion(sets: sets, weight: top, reps: reps,
                             note: note ?? "Deja 1–2 reps en reserva; solo la última serie va con todo.", lastTime: last)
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
