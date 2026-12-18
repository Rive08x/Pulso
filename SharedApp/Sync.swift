import Foundation
import WatchConnectivity
import PulsoCore

/// Keeps the iPhone and the watch in step. No App Groups needed (free account).
/// iPhone → watch: settings, routines, combos (application context).
/// Watch → iPhone: each finished workout (queued user info, delivered even if the phone app is closed).
final class Sync: NSObject, WCSessionDelegate {
    static let shared = Sync()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    @MainActor
    func pushState() {
        #if os(iOS)
        guard WCSession.default.activationState == .activated, WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        var s = AppStore.shared.state
        s.stateVersion = Date()
        // Keep the context small: the watch only needs recent logs for progression.
        s.logs = Array(s.logs.suffix(60))
        if let data = try? JSONEncoder().encode(s) {
            try? WCSession.default.updateApplicationContext(["state": data])
        }
        #endif
    }

    func send(unknownFood text: String) {
        guard WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo(["unknownFood": text])
    }

    func send(noSchoolToday on: Bool) {
        guard WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo(["noSchoolToday": on])
    }

    func send(log: WorkoutLog, nextRoutine: Int) {
        guard WCSession.default.activationState == .activated, let data = try? JSONEncoder().encode(log) else { return }
        WCSession.default.transferUserInfo(["log": data, "next": nextRoutine])
    }

    // MARK: Delegate

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        #if os(watchOS)
        let ctx = session.receivedApplicationContext
        if !ctx.isEmpty { handle(context: ctx) }
        #else
        Task { @MainActor in self.pushState() }
        #endif
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        handle(context: applicationContext)
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if let t = userInfo["unknownFood"] as? String {
            Task { @MainActor in AppStore.shared.receive(unknownFood: t) }
            return
        }
        if let on = userInfo["noSchoolToday"] as? Bool {
            Task { @MainActor in AppStore.shared.receive(noSchoolToday: on) }
            return
        }
        guard let data = userInfo["log"] as? Data, let log = try? JSONDecoder().decode(WorkoutLog.self, from: data) else { return }
        let next = userInfo["next"] as? Int ?? 0
        // The watch already sent it to Hevy when the workout ended.
        Task { @MainActor in AppStore.shared.receive(log: log, nextRoutine: next) }
    }

    private func handle(context: [String: Any]) {
        guard let data = context["state"] as? Data, let s = try? JSONDecoder().decode(SavedState.self, from: data) else { return }
        Task { @MainActor in AppStore.shared.apply(remote: s) }
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
    #endif
}
