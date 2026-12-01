import Foundation
import SwiftUI
import PulsoCore

/// What each device keeps on disk. The iPhone is the editor; the watch gets a copy over WatchConnectivity.
struct SavedState: Codable {
    var profile = Profile.alvaro
    var profileSet = false
    var routines: [Routine] = RoutinePresets.alvaro
    var nextRoutine = 0
    var logs: [WorkoutLog] = []
    var presets: [MealPreset] = PlanDefaults.combos()
    var customFoods: [FoodItem] = []
    var hevyKey = ""
    var hevyTemplates: [String: String] = [:]
    var restTimerEnabled = true
    var stateVersion = Date.distantPast
}

@MainActor
final class AppStore: ObservableObject {
    static let shared = AppStore()
    /// Launch argument used by CI to take simulator screenshots with sample data.
    static let demo = ProcessInfo.processInfo.arguments.contains("-demo")

    @Published var state: SavedState { didSet { save() } }
    @Published var snapshot: DaySnapshot?
    @Published var foodHistory: [FoodLogEntry] = []
    @Published var refreshing = false
    @Published var lastError: String?

    private let url: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("pulso-state.json")

    private init() {
        if let data = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(SavedState.self, from: data) {
            state = s
        } else {
            state = SavedState()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(state) { try? data.write(to: url, options: .atomic) }
        #if os(iOS)
        Sync.shared.pushState()
        #endif
    }

    // MARK: Derived

    var todayRoutine: Routine? { Routine.forToday(state.routines, next: state.nextRoutine) }

    /// The plan has days and today isn't one of them.
    var restDay: Bool { !state.routines.isEmpty && todayRoutine == nil }

    var creatineToday: Bool { todayFoods.contains { $0.name == "Creatina" } }

    /// The plan combo for this time of day ("11:30 Cacahuates + Lala"), from the HH:MM at the start of its name.
    var comboNow: MealPreset? {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let now = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let timed = state.presets.compactMap { p -> (MealPreset, Int)? in
            let parts = p.name.prefix(5).split(separator: ":")
            guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
            return (p, h * 60 + m)
        }
        let eaten = Set(todayFoods.map(\.name))
        return timed.filter { $0.1 <= now + 45 && !$0.0.items.allSatisfy({ eaten.contains($0.name) }) }
            .max { $0.1 < $1.1 }?.0
    }

    var trainedToday: Bool {
        state.logs.contains { Calendar.current.isDateInToday($0.start) }
    }

    func exercise(_ id: String) -> Exercise? {
        if let e = ExerciseLibrary.byId(id) { return e }
        for r in state.routines { if let e = r.customExercises.first(where: { $0.id == id }) { return e } }
        return nil
    }

    var allSets: [LoggedSet] { state.logs.flatMap(\.sets) }

    var foodDatabase: FoodDatabase {
        state.customFoods.isEmpty ? .shared : FoodDatabase(items: state.customFoods + FoodDatabase.shared.items)
    }

    var todayFoods: [FoodLogEntry] {
        foodHistory.filter { Calendar.current.isDateInToday($0.date) }.sorted { $0.date > $1.date }
    }

    var suggestions: [FoodLogEntry] {
        let ranked = FoodSuggestions.rank(history: foodHistory, limit: 6)
        if ranked.count >= 4 { return ranked }
        let defaults = FoodSuggestions.defaults(hour: Calendar.current.component(.hour, from: Date()))
        return ranked + defaults.filter { d in !ranked.contains { $0.name == d.name } }.prefix(6 - ranked.count)
    }

    // MARK: Actions

    func refresh() async {
        if Self.demo { snapshot = .placeholder; return }
        guard HK.isAvailable else { return }
        refreshing = true
        defer { refreshing = false }
        if !state.profileSet {
            let d = HK.profileDefaults()
            if let a = d.age { state.profile.age = a }
            if let s = d.sex { state.profile.sex = s }
        }
        foodHistory = (try? await HK.foodHistory(days: 45)) ?? foodHistory
        let ctx = Engine.Context(profile: state.profile, routineName: trainedToday ? nil : todayRoutine?.name, trainedToday: trainedToday,
                                 restDay: restDay, creatineDone: state.profile.creatineDaily == true ? creatineToday : nil)
        snapshot = await Engine.compute(ctx)
    }

    func log(_ entries: [FoodLogEntry]) async {
        for var e in entries {
            e.date = Date()
            do {
                try await HK.saveFood(e)
                foodHistory.append(e)
            } catch {
                lastError = "No se pudo guardar en Salud: \(error.localizedDescription)"
            }
        }
        await refresh()
    }

    func deleteFood(_ e: FoodLogEntry) async {
        try? await HK.deleteFood(id: e.id)
        foodHistory.removeAll { $0.id == e.id }
        await refresh()
    }

    func finish(_ log: WorkoutLog) {
        var s = state
        s.logs.append(log)
        if s.logs.count > 400 { s.logs.removeFirst(s.logs.count - 400) }
        s.nextRoutine += 1
        state = s
        Sync.shared.send(log: log, nextRoutine: s.nextRoutine)
        Task { await sendToHevy(log) }
    }

    func sendToHevy(_ log: WorkoutLog) async {
        guard !state.hevyKey.isEmpty, !log.sentToHevy else { return }
        let client = HevyClient(apiKey: state.hevyKey)
        do {
            if state.hevyTemplates.isEmpty { await refreshHevyTemplates() }
            let map = state.hevyTemplates
            try await client.post(log) { id in id.hasPrefix("hevy:") ? String(id.dropFirst(5)) : map[id] }
            if let i = state.logs.firstIndex(where: { $0.id == log.id }) { state.logs[i].sentToHevy = true }
        } catch {
            lastError = error.localizedDescription
        }
    }

    func refreshHevyTemplates() async {
        guard !state.hevyKey.isEmpty, let templates = try? await HevyClient(apiKey: state.hevyKey).exerciseTemplates() else { return }
        let lookup = HevyClient.templateLookup(templates: templates)
        var map: [String: String] = [:]
        for e in ExerciseLibrary.all { if let t = lookup(e.id) { map[e.id] = t } }
        state.hevyTemplates = map
    }

    /// Merges what the other device sent.
    func apply(remote: SavedState) {
        var s = state
        #if os(watchOS)
        // The iPhone owns settings; keep the watch's own logs and merge.
        let mine = Set(s.logs.map(\.id))
        s.profile = remote.profile
        s.profileSet = remote.profileSet
        s.routines = remote.routines
        s.presets = remote.presets
        s.customFoods = remote.customFoods
        s.hevyKey = remote.hevyKey
        s.hevyTemplates = remote.hevyTemplates
        s.restTimerEnabled = remote.restTimerEnabled
        s.nextRoutine = max(s.nextRoutine, remote.nextRoutine)
        s.logs += remote.logs.filter { !mine.contains($0.id) }
        s.logs.sort { $0.start < $1.start }
        #endif
        s.stateVersion = remote.stateVersion
        state = s
    }

    func receive(log: WorkoutLog, nextRoutine: Int) {
        var s = state
        if !s.logs.contains(where: { $0.id == log.id }) { s.logs.append(log) }
        s.logs.sort { $0.start < $1.start }
        s.nextRoutine = max(s.nextRoutine, nextRoutine)
        state = s
    }
}
