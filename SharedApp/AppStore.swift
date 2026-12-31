import Foundation
import SwiftUI
import WidgetKit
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
    var schoolPlan = PlanDefaults.schoolDay()
    var freePlan = PlanDefaults.freeDay()
    var calendar = SchoolCalendar()
    var mealReminders = true
    /// Foods that couldn't be written to Salud yet (phone locked); retried on the next refresh.
    var pendingFoods: [FoodLogEntry] = []
    /// Version of the suggested gym plan these routines were last upgraded to.
    var planVersion = RoutinePresets.planVersion
    /// Things you said that weren't in the menu.
    var unknownFoods: [PendingFood] = []
    /// When you usually train (minutes after midnight) and whether to remind you.
    var trainingTime = 18 * 60
    var trainingReminders = true

    init() {}

    enum CodingKeys: String, CodingKey {
        case profile, profileSet, routines, nextRoutine, logs, presets, customFoods, hevyKey, hevyTemplates
        case restTimerEnabled, stateVersion, schoolPlan, freePlan, calendar, mealReminders, pendingFoods, planVersion, unknownFoods, trainingTime, trainingReminders
    }

    /// Every field is optional on disk so new versions never wipe what you saved.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SavedState()
        profile = (try? c.decode(Profile.self, forKey: .profile)) ?? d.profile
        profileSet = (try? c.decode(Bool.self, forKey: .profileSet)) ?? d.profileSet
        routines = (try? c.decode([Routine].self, forKey: .routines)) ?? d.routines
        nextRoutine = (try? c.decode(Int.self, forKey: .nextRoutine)) ?? d.nextRoutine
        logs = (try? c.decode([WorkoutLog].self, forKey: .logs)) ?? d.logs
        presets = (try? c.decode([MealPreset].self, forKey: .presets)) ?? d.presets
        customFoods = (try? c.decode([FoodItem].self, forKey: .customFoods)) ?? d.customFoods
        hevyKey = (try? c.decode(String.self, forKey: .hevyKey)) ?? d.hevyKey
        hevyTemplates = (try? c.decode([String: String].self, forKey: .hevyTemplates)) ?? d.hevyTemplates
        restTimerEnabled = (try? c.decode(Bool.self, forKey: .restTimerEnabled)) ?? d.restTimerEnabled
        stateVersion = (try? c.decode(Date.self, forKey: .stateVersion)) ?? d.stateVersion
        schoolPlan = (try? c.decode(MealPlan.self, forKey: .schoolPlan)) ?? d.schoolPlan
        freePlan = (try? c.decode(MealPlan.self, forKey: .freePlan)) ?? d.freePlan
        calendar = (try? c.decode(SchoolCalendar.self, forKey: .calendar)) ?? d.calendar
        mealReminders = (try? c.decode(Bool.self, forKey: .mealReminders)) ?? d.mealReminders
        pendingFoods = (try? c.decode([FoodLogEntry].self, forKey: .pendingFoods)) ?? []
        // Saved before versions existed = version 1.
        planVersion = (try? c.decode(Int.self, forKey: .planVersion)) ?? 1
        unknownFoods = (try? c.decode([PendingFood].self, forKey: .unknownFoods)) ?? []
        trainingTime = (try? c.decode(Int.self, forKey: .trainingTime)) ?? d.trainingTime
        trainingReminders = (try? c.decode(Bool.self, forKey: .trainingReminders)) ?? d.trainingReminders
    }

    func plan(for type: DayType) -> MealPlan { type == .school ? schoolPlan : freePlan }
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
        if let data = try? Data(contentsOf: url), var s = try? JSONDecoder().decode(SavedState.self, from: data) {
            if s.planVersion < RoutinePresets.planVersion {
                s.routines = RoutinePresets.upgrade(s.routines, from: s.planVersion)
                // The first versions shipped 175 cm as a placeholder; he is 190.
                if s.planVersion < 3 && s.profile.heightCm == 175 { s.profile.heightCm = 190 }
                s.planVersion = RoutinePresets.planVersion
            }
            state = s
        } else {
            state = SavedState()
        }
    }

    /// Hands today's plan, what you ate and the scores to the complications.
    func publishWidgets() {
        let w = weekTraining
        SharedData.write(WidgetData(schoolPlan: state.schoolPlan, freePlan: state.freePlan, calendar: state.calendar,
                                    eatenDay: SchoolCalendar.key(Date()), eaten: todayFoods.map(\.name), snapshot: snapshot,
                                    weekDone: w.done, weekPlanned: w.planned, todayRoutine: trainedToday ? nil : todayRoutine?.name))
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(state) { try? data.write(to: url, options: .atomic) }
        if !trainedToday, todayRoutine != nil, let d = daysSinceWorkout, d >= 4 {
            snapshot?.coach = "Llevas \(d) días sin entrenar. Hoy no tiene que ser perfecto: haz la versión corta de 20 min."
        }
        publishWidgets()
        #if os(iOS)
        Sync.shared.pushState()
        #endif
    }

    // MARK: Derived

    var todayRoutine: Routine? { Routine.forToday(state.routines, next: state.nextRoutine) }

    /// The plan has days and today isn't one of them.
    var restDay: Bool { !state.routines.isEmpty && todayRoutine == nil }

    var creatineToday: Bool { todayFoods.contains { $0.name == "Creatina" } }

    var todayType: DayType { state.calendar.dayType(Date()) }
    var todayPlan: MealPlan { state.plan(for: todayType) }

    var minutesNow: Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// The meal of your plan to eat now, if you haven't logged it.
    var mealNow: MealSlot? { todayPlan.current(minutes: minutesNow, eatenNames: Set(todayFoods.map(\.name))) }

    /// What is still missing from today's targets.
    var remainingToday: Nutrients {
        guard let s = snapshot else { return .zero }
        return Nutrients(kcal: Double(s.targets.kcal), protein: Double(s.targets.protein), carbs: Double(s.targets.carbs), fat: Double(s.targets.fat))
            .minus(s.eaten)
    }

    /// Meals sized to what you still need today. Computed on the device, no internet.
    var mealSuggestions: [MealSuggestion] {
        let eaten = Set(todayFoods.map(\.name))
        let left = todayPlan.slots.filter { $0.time > minutesNow - 45 && !$0.items.isEmpty && !$0.items.allSatisfy { eaten.contains($0.name) } }.count
        let mine = state.presets.map { MealIdea(name: $0.name, kind: .colacion, items: $0.items) }
        return MealIdeas.suggest(remaining: remainingToday, mealsLeft: max(1, left), hour: minutesNow / 60,
                                 dislikes: state.profile.dislikeList, lactoseFree: state.profile.lactoseFree == true,
                                 extra: mine, db: foodDatabase)
    }

    func logWeight(_ kg: Double) async {
        do {
            try await HK.saveWeight(kg: kg)
            state.profile.weightKg = kg
        } catch {
            lastError = "No se pudo guardar el peso: \(error.localizedDescription)"
        }
        await refresh()
    }

    func setNoSchoolToday(_ on: Bool) {
        state.calendar.setNoSchool(Date(), on)
        #if os(watchOS)
        Sync.shared.send(noSchoolToday: on)
        #else
        Reminders.schedule(self)
        #endif
        Task { await refresh() }
    }

    func logMeal(_ slot: MealSlot) async {
        await log(slot.items)
        #if os(iOS)
        Reminders.cancelToday(slot)
        #endif
    }

    /// Workouts done Monday–Sunday this week vs the plan's training days.
    var weekTraining: (done: Int, planned: Int) {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        let start = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let days = Set(state.logs.filter { $0.start >= start }.map { cal.startOfDay(for: $0.start) })
        let planned = state.routines.contains { !$0.weekdays.isEmpty } ? state.routines.reduce(0) { $0 + $1.weekdays.count } : 4
        return (days.count, planned)
    }

    /// Days since the last workout (nil = never).
    var daysSinceWorkout: Int? {
        guard let last = state.logs.map(\.start).max() else { return nil }
        return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: last), to: Calendar.current.startOfDay(for: Date())).day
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

    /// Asked once per launch: after a reinstall that adds the Health permission, the sheet must show again.
    private static var askedHealthThisLaunch = false

    func refresh() async {
        if Self.demo { snapshot = .placeholder; return }
        guard HK.isAvailable else { return }
        if !Self.askedHealthThisLaunch {
            Self.askedHealthThisLaunch = true
            do { try await HK.requestAuthorization() } catch { lastError = "Salud: \(error.localizedDescription)" }
        }
        refreshing = true
        defer { refreshing = false }
        if !state.pendingFoods.isEmpty {
            var left: [FoodLogEntry] = []
            for e in state.pendingFoods {
                do { try await HK.saveFood(e) } catch { left.append(e) }
            }
            state.pendingFoods = left
        }
        if !state.profileSet {
            let d = HK.profileDefaults()
            if let a = d.age { state.profile.age = a }
            if let s = d.sex { state.profile.sex = s }
        }
        foodHistory = (try? await HK.foodHistory(days: 45)) ?? foodHistory
        let ctx = Engine.Context(profile: state.profile, routineName: trainedToday ? nil : todayRoutine?.name, trainedToday: trainedToday,
                                 restDay: restDay, creatineDone: state.profile.creatineDaily == true ? creatineToday : nil)
        snapshot = await Engine.compute(ctx)
        publishWidgets()
        #if os(iOS)
        Reminders.schedule(self)
        #endif
    }

    func log(_ entries: [FoodLogEntry]) async {
        for var e in entries {
            e.date = Date()
            do {
                try await HK.saveFood(e)
                foodHistory.append(e)
            } catch {
                // Usually the phone is locked; keep it and save it later.
                var s = state
                s.pendingFoods.append(e)
                state = s
                foodHistory.append(e)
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
        s.planVersion = remote.planVersion
        s.trainingTime = remote.trainingTime
        s.trainingReminders = remote.trainingReminders
        s.unknownFoods = remote.unknownFoods
        s.presets = remote.presets
        s.customFoods = remote.customFoods
        s.hevyKey = remote.hevyKey
        s.hevyTemplates = remote.hevyTemplates
        s.restTimerEnabled = remote.restTimerEnabled
        s.schoolPlan = remote.schoolPlan
        s.freePlan = remote.freePlan
        s.calendar = remote.calendar
        s.mealReminders = remote.mealReminders
        s.nextRoutine = max(s.nextRoutine, remote.nextRoutine)
        s.logs += remote.logs.filter { !mine.contains($0.id) }
        s.logs.sort { $0.start < $1.start }
        #endif
        s.stateVersion = remote.stateVersion
        state = s
    }

    func receive(noSchoolToday on: Bool) {
        state.calendar.setNoSchool(Date(), on)
        #if os(iOS)
        Reminders.schedule(self)
        #endif
    }

    func receive(log: WorkoutLog, nextRoutine: Int) {
        var s = state
        if !s.logs.contains(where: { $0.id == log.id }) { s.logs.append(log) }
        s.logs.sort { $0.start < $1.start }
        s.nextRoutine = max(s.nextRoutine, nextRoutine)
        state = s
    }
}
