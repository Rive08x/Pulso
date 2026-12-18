import Foundation
import UserNotifications
import PulsoCore

/// Meal reminders: scheduled on the iPhone for the next 7 days, so they also show on the watch when the phone is locked.
/// Each one has "Ya me lo comí" (logs the whole meal to Salud) and "En 15 min".
enum Reminders {
    static let category = "PULSO_MEAL"
    static let logAction = "LOG"
    static let snoozeAction = "SNOOZE"
    static let handler = NotificationHandler()

    static func setUp() {
        let center = UNUserNotificationCenter.current()
        center.delegate = handler
        let log = UNNotificationAction(identifier: logAction, title: "Ya me lo comí", options: [])
        let snooze = UNNotificationAction(identifier: snoozeAction, title: "En 15 min", options: [])
        center.setNotificationCategories([UNNotificationCategory(identifier: category, actions: [log, snooze], intentIdentifiers: [])])
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func id(_ dayKey: String, _ slot: MealSlot) -> String { "meal-\(dayKey)-\(slot.time)" }

    @MainActor
    static func schedule(_ store: AppStore) {
        let center = UNUserNotificationCenter.current()
        let state = store.state
        let eatenToday = Set(store.todayFoods.map(\.name))
        let trainedToday = store.trainedToday
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("meal-") || $0.hasPrefix("sign-") || $0.hasPrefix("gym-") })
            scheduleSignature(center)
            scheduleTraining(center, state: state, trainedToday: trainedToday)
            guard state.mealReminders else { return }
            let cal = Calendar.current
            let today = cal.startOfDay(for: Date())
            for offset in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
                let type = state.calendar.dayType(day, calendar: cal)
                let key = SchoolCalendar.key(day, calendar: cal)
                for slot in state.plan(for: type).slots where slot.remind && !slot.items.isEmpty {
                    let fire = day.addingTimeInterval(TimeInterval(slot.time * 60))
                    guard fire > Date() else { continue }
                    if offset == 0, slot.items.allSatisfy({ eatenToday.contains($0.name) }) { continue }
                    let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    center.add(UNNotificationRequest(identifier: id(key, slot), content: content(slot, type: type, key: key), trigger: trigger))
                }
            }
        }
    }

    /// On training days at your usual time: what's on, and the 20-minute way out when there's no energy.
    static func scheduleTraining(_ center: UNUserNotificationCenter, state: SavedState, trainedToday: Bool) {
        guard state.trainingReminders else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        for offset in 0..<7 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            if offset == 0 && trainedToday { continue }
            guard let r = Routine.forToday(state.routines, next: state.nextRoutine + offset, date: day, calendar: cal) else { continue }
            let fire = day.addingTimeInterval(TimeInterval(state.trainingTime * 60))
            guard fire > Date() else { continue }
            let c = UNMutableNotificationContent()
            c.title = "Hoy toca \(r.name)"
            c.body = "\(r.note ?? "\(r.exercises.count) ejercicios"). ¿Sin ganas? Haz la versión de 20 min: 3 ejercicios y listo. Medio entreno cuenta."
            c.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(identifier: "gym-\(SchoolCalendar.key(day, calendar: cal))", content: c,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }

    /// Warns 2 days, 1 day and 3 hours before the free 7-day signature runs out.
    static func scheduleSignature(_ center: UNUserNotificationCenter) {
        guard let end = ProvisionInfo.expiration else { return }
        let cal = Calendar.current
        for (hours, text) in [(48.0, "en 2 días"), (24.0, "mañana"), (3.0, "en 3 horas")] {
            let fire = end.addingTimeInterval(-hours * 3600)
            guard fire > Date() else { continue }
            let c = UNMutableNotificationContent()
            c.title = "Renueva Pulso: la firma vence \(text)"
            c.body = "Conecta el iPhone a la compu, abre el instalador y dale Sign and install. Si no, Pulso deja de abrir."
            c.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(identifier: "sign-\(Int(hours))", content: c,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }

    static func content(_ slot: MealSlot, type: DayType, key: String) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = "\(slot.clock) · \(slot.name)"
        c.body = "\(slot.summary). \(Int(slot.nutrients.kcal)) kcal, \(Int(slot.nutrients.protein)) g de proteína."
        c.sound = .default
        c.categoryIdentifier = category
        c.threadIdentifier = "pulso-meals"
        c.userInfo = ["slot": slot.id.uuidString, "type": type.rawValue, "day": key]
        return c
    }

    @MainActor
    static func cancelToday(_ slot: MealSlot) {
        let key = SchoolCalendar.key(Date())
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id(key, slot)])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id(key, slot)])
    }
}

final class NotificationHandler: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let idText = info["slot"] as? String, let typeRaw = info["type"] as? String,
              let type = DayType(rawValue: typeRaw) else { return }
        switch response.actionIdentifier {
        case Reminders.logAction:
            await MainActor.run {
                let store = AppStore.shared
                if let slot = store.state.plan(for: type).slots.first(where: { $0.id.uuidString == idText }) {
                    Task { await store.logMeal(slot) }
                }
            }
            // Give HealthKit a moment before the app is suspended again.
            try? await Task.sleep(for: .seconds(2))
        case Reminders.snoozeAction:
            let content = response.notification.request.content.mutableCopy() as? UNMutableNotificationContent ?? UNMutableNotificationContent()
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 15 * 60, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: response.notification.request.identifier + "-snooze",
                                                        content: content, trigger: trigger))
        default:
            break
        }
    }
}
