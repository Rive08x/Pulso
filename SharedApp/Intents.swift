import AppIntents
import Foundation
import PulsoCore

/// "Oye Siri, anota comida en Pulso" → "¿Qué comiste?" → "tres huevos con jamón y una coca".
struct LogFoodIntent: AppIntent {
    static let title: LocalizedStringResource = "Anotar comida"
    static let description = IntentDescription("Registra lo que comiste diciéndolo con tus palabras.")
    static let openAppWhenRun = false

    @Parameter(title: "Comida", requestValueDialog: IntentDialog("¿Qué comiste?"))
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await AppStore.shared.refresh()
        let msg = await AppStore.shared.logSpoken(text)
        return .result(dialog: "\(msg)")
    }
}

/// "Oye Siri, ya comí en Pulso" → logs the meal of your plan for this time.
struct LogPlanMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Registrar lo que toca"
    static let description = IntentDescription("Registra la comida de tu plan que toca a esta hora.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.shared
        await store.refresh()
        guard let meal = store.mealNow else {
            return .result(dialog: "Ahorita no te toca ninguna comida de tu plan. \(store.statusSentence)")
        }
        await store.logMeal(meal)
        return .result(dialog: "Anoté \(meal.name): \(Int(meal.nutrients.kcal)) kcal. \(store.statusSentence)")
    }
}

struct LogWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Anotar agua"
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try? await HK.saveWater(ml: 250)
        await AppStore.shared.refresh()
        let s = AppStore.shared.snapshot
        let l = String(format: "%.2f", (s?.waterMl ?? 0) / 1000)
        return .result(dialog: "Un vaso de agua anotado. Llevas \(l) litros.")
    }
}

struct LogCreatineIntent: AppIntent {
    static let title: LocalizedStringResource = "Anotar creatina"
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.shared
        await store.refresh()
        if store.creatineToday { return .result(dialog: "Ya tenías tu creatina de hoy.") }
        if let c = store.foodDatabase.items.first(where: { $0.name == "Creatina" }) {
            await store.log([FoodLogEntry(item: c, portion: c.defaultPortion, quantity: 1)])
        }
        return .result(dialog: "Creatina anotada. Bien.")
    }
}

/// "Oye Siri, ¿cuánto me falta en Pulso?"
struct StatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Cuánto me falta"
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await AppStore.shared.refresh()
        return .result(dialog: "\(AppStore.shared.statusSentence)")
    }
}

struct PulsoShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogFoodIntent(), phrases: [
            "Anota comida en \(.applicationName)",
            "Registra comida en \(.applicationName)",
            "Comí en \(.applicationName)",
            "Anota en \(.applicationName)",
        ], shortTitle: "Anotar comida", systemImageName: "fork.knife")
        AppShortcut(intent: LogPlanMealIntent(), phrases: [
            "Ya comí en \(.applicationName)",
            "Registra lo que toca en \(.applicationName)",
        ], shortTitle: "Ya comí lo que toca", systemImageName: "checkmark.circle")
        AppShortcut(intent: LogWaterIntent(), phrases: [
            "Anota agua en \(.applicationName)",
            "Tomé agua en \(.applicationName)",
        ], shortTitle: "Vaso de agua", systemImageName: "drop.fill")
        AppShortcut(intent: LogCreatineIntent(), phrases: [
            "Anota creatina en \(.applicationName)",
            "Ya me tomé la creatina en \(.applicationName)",
        ], shortTitle: "Creatina", systemImageName: "pills.fill")
        AppShortcut(intent: StatusIntent(), phrases: [
            "Cuánto me falta en \(.applicationName)",
            "Qué me toca en \(.applicationName)",
        ], shortTitle: "Cuánto me falta", systemImageName: "chart.pie")
    }
}
