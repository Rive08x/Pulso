import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Optional sync with Hevy (needs a Hevy Pro personal API key, sent in the `api-key` header).
public struct HevyClient: Sendable {
    public let apiKey: String
    let base = URL(string: "https://api.hevyapp.com")!

    public init(apiKey: String) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public enum HevyError: LocalizedError {
        case http(Int, String)
        public var errorDescription: String? {
            switch self {
            case .http(401, _), .http(403, _): return "La llave de Hevy no es válida (se necesita Hevy Pro)."
            case let .http(code, body): return "Hevy respondió \(code): \(body.prefix(120))"
            }
        }
    }

    // MARK: Models (snake_case)

    public struct HevySet: Codable, Sendable {
        public let type: String?
        public let weight_kg: Double?
        public let reps: Double?
        public let rep_range: RepRange?
        public struct RepRange: Codable, Sendable {
            public let start: Double?
            public let end: Double?
        }
    }

    public struct HevyRoutineExercise: Codable, Sendable {
        public let title: String
        public let exercise_template_id: String
        public let rest_seconds: Int?
        public let sets: [HevySet]
    }

    public struct HevyRoutine: Codable, Sendable {
        public let id: String
        public let title: String
        public let exercises: [HevyRoutineExercise]
    }

    public struct HevyTemplate: Codable, Sendable {
        public let id: String
        public let title: String
        public let primary_muscle_group: String?
    }

    struct RoutinePage: Codable { let page: Int; let page_count: Int; let routines: [HevyRoutine] }
    struct TemplatePage: Codable { let page: Int; let page_count: Int; let exercise_templates: [HevyTemplate] }

    // MARK: Requests

    func request(_ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Data? = nil) async throws -> Data {
        var comps = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.setValue(apiKey, forHTTPHeaderField: "api-key")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw HevyError.http(code, String(decoding: data, as: UTF8.self)) }
        return data
    }

    public func validate() async throws {
        _ = try await request("/v1/user/info")
    }

    public func routines() async throws -> [HevyRoutine] {
        var all: [HevyRoutine] = []
        var page = 1
        while true {
            let data = try await request("/v1/routines", query: [.init(name: "page", value: "\(page)"), .init(name: "pageSize", value: "10")])
            let p = try JSONDecoder().decode(RoutinePage.self, from: data)
            all += p.routines
            if page >= p.page_count || page >= 20 { break }
            page += 1
        }
        return all
    }

    public func exerciseTemplates() async throws -> [HevyTemplate] {
        var all: [HevyTemplate] = []
        var page = 1
        while true {
            let data = try await request("/v1/exercise_templates", query: [.init(name: "page", value: "\(page)"), .init(name: "pageSize", value: "100")])
            let p = try JSONDecoder().decode(TemplatePage.self, from: data)
            all += p.exercise_templates
            if page >= p.page_count || page >= 20 { break }
            page += 1
        }
        return all
    }

    /// Sends a finished workout. Exercises without a known Hevy template are skipped.
    public func post(_ log: WorkoutLog, templateFor: (String) -> String?) async throws {
        let iso = ISO8601DateFormatter()
        var exercises: [[String: Any]] = []
        var order: [String] = []
        for s in log.sets where !order.contains(s.exerciseId) { order.append(s.exerciseId) }
        for id in order {
            guard let tid = templateFor(id) else { continue }
            let sets = log.sets.filter { $0.exerciseId == id }.map { s -> [String: Any] in
                var d: [String: Any] = ["type": s.warmup ? "warmup" : "normal"]
                if s.unit == .seconds { d["duration_seconds"] = s.reps } else { d["weight_kg"] = s.weightKg; d["reps"] = s.reps }
                if let r = s.rpe, [6, 7, 7.5, 8, 8.5, 9, 9.5, 10].contains(r) { d["rpe"] = r }
                return d
            }
            exercises.append(["exercise_template_id": tid, "sets": sets])
        }
        guard !exercises.isEmpty else { return }
        let body: [String: Any] = ["workout": [
            "title": log.routineName,
            "description": "Registrado con Pulso",
            "start_time": iso.string(from: log.start),
            "end_time": iso.string(from: log.end),
            "is_private": false,
            "exercises": exercises,
        ]]
        _ = try await request("/v1/workouts", method: "POST", body: try JSONSerialization.data(withJSONObject: body))
    }

    // MARK: Mapping

    /// Converts Hevy routines to Pulso routines, matching library exercises by Hevy title.
    public static func convert(_ routines: [HevyRoutine], templates: [HevyTemplate]) -> [Routine] {
        let muscleOf = Dictionary(templates.map { ($0.id, $0.primary_muscle_group ?? "") }, uniquingKeysWith: { a, _ in a })
        return routines.map { hr in
            var custom: [Exercise] = []
            let exercises = hr.exercises.map { he -> RoutineExercise in
                let lib = ExerciseLibrary.all.first { ($0.hevyTitle ?? "").caseInsensitiveCompare(he.title) == .orderedSame }
                let id = lib?.id ?? "hevy:\(he.exercise_template_id)"
                if lib == nil, !custom.contains(where: { $0.id == id }) {
                    custom.append(Exercise(id: id, name: he.title, primary: Muscle.fromHevy(muscleOf[he.exercise_template_id] ?? ""),
                                           hevyTitle: he.title))
                }
                let working = he.sets.filter { $0.type != "warmup" }
                let lo = Int(working.compactMap { $0.rep_range?.start ?? $0.reps }.min() ?? 8)
                let hi = Int(working.compactMap { $0.rep_range?.end ?? $0.reps }.max() ?? Double(lo))
                return RoutineExercise(exerciseId: id, sets: max(1, working.count), repMin: lo, repMax: max(lo, hi),
                                       restSeconds: he.rest_seconds, startWeight: working.compactMap(\.weight_kg).max())
            }
            return Routine(name: hr.title, exercises: exercises, customExercises: custom, hevyId: hr.id)
        }
    }

    /// Hevy template id for a Pulso exercise id.
    public static func templateLookup(templates: [HevyTemplate]) -> (String) -> String? {
        let byTitle = Dictionary(templates.map { ($0.title.lowercased(), $0.id) }, uniquingKeysWith: { a, _ in a })
        return { id in
            if id.hasPrefix("hevy:") { return String(id.dropFirst(5)) }
            guard let t = ExerciseLibrary.byId(id)?.hevyTitle?.lowercased() else { return nil }
            return byTitle[t]
        }
    }
}
