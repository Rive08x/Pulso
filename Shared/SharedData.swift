import Foundation
import PulsoCore

/// What the watch app hands to its complications through the App Group the installer grants.
struct WidgetData: Codable {
    var schoolPlan: MealPlan
    var freePlan: MealPlan
    var calendar: SchoolCalendar
    var eatenDay: String
    var eaten: [String]
    var snapshot: DaySnapshot?
    var weekDone: Int?
    var weekPlanned: Int?
    var todayRoutine: String?
    var written = Date()

    func plan(for date: Date) -> MealPlan {
        calendar.dayType(date) == .school ? schoolPlan : freePlan
    }

    func eatenNames(on date: Date) -> Set<String> {
        eatenDay == SchoolCalendar.key(date) ? Set(eaten) : []
    }
}

enum SharedData {
    static let key = "pulso.widget"

    static var defaults: UserDefaults? {
        guard let group = ProvisionInfo.appGroups.first else { return nil }
        return UserDefaults(suiteName: group)
    }

    static func write(_ d: WidgetData) {
        guard let defaults, let data = try? JSONEncoder().encode(d) else { return }
        defaults.set(data, forKey: key)
    }

    static func read() -> WidgetData? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetData.self, from: data)
    }
}
