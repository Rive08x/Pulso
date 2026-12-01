import SwiftUI
import HealthKit
import WatchKit
import PulsoCore

/// 60-second stress check: a short mind-and-body session gives heart rate about once per second.
@MainActor
final class SpotMonitor: NSObject, ObservableObject, HKLiveWorkoutBuilderDelegate, HKWorkoutSessionDelegate {
    @Published var bpm: [Double] = []
    @Published var secondsLeft = 60
    @Published var result: Stress.Spot?
    @Published var error: String?

    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var timer: Timer?

    func start(restingHR: Double) {
        bpm = []
        result = nil
        secondsLeft = 60
        let config = HKWorkoutConfiguration()
        config.activityType = .mindAndBody
        config.locationType = .indoor
        do {
            let s = try HKWorkoutSession(healthStore: HK.store, configuration: config)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: HK.store, workoutConfiguration: config)
            s.delegate = self
            b.delegate = self
            session = s
            builder = b
            s.startActivity(with: Date())
            b.beginCollection(withStart: Date()) { _, _ in }
        } catch {
            self.error = error.localizedDescription
            return
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.secondsLeft -= 1
                if self.secondsLeft <= 0 { self.finish(restingHR: restingHR) }
            }
        }
    }

    func finish(restingHR: Double) {
        timer?.invalidate()
        session?.end()
        builder?.endCollection(withEnd: Date()) { [weak self] _, _ in
            Task { @MainActor in self?.builder?.discardWorkout() }
        }
        result = Stress.spot(bpm: bpm, restingHR: restingHR)
        if result == nil { error = "No hubo suficiente pulso. Aprieta un poco la correa." }
        WKInterfaceDevice.current().play(.success)
    }

    func stop() {
        timer?.invalidate()
        session?.end()
        builder?.discardWorkout()
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        guard let v = workoutBuilder.statistics(for: HKQuantityType(.heartRate))?.mostRecentQuantity()?.doubleValue(for: HK.bpm) else { return }
        Task { @MainActor in self.bpm.append(v) }
    }
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {}
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in self.error = error.localizedDescription }
    }
}

struct StressCheckView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var monitor = SpotMonitor()

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                if let r = monitor.result {
                    HStack(alignment: .lastTextBaseline) {
                        BigNumber(value: r.score)
                        Chip(text: r.level.rawValue, color: Palette.stress)
                    }
                    InfoRow(label: "FC promedio", value: "\(r.meanHR) lpm")
                    InfoRow(label: "Tu base", value: "\(r.baseHR) lpm")
                    InfoRow(label: "Variación", value: r.stability)
                    Button("Otra vez") { monitor.start(restingHR: store.snapshot?.restingHR ?? 60) }.tint(Palette.stress)
                } else if let e = monitor.error {
                    Text(e).font(.system(size: 13, design: .rounded))
                } else {
                    ZStack {
                        Ring(progress: Double(60 - monitor.secondsLeft) / 60, lineWidth: 8, color: Palette.stress)
                        VStack(spacing: 0) {
                            Text("♥ \(Int(monitor.bpm.last ?? 0))").font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(Palette.heart)
                            Text("\(monitor.secondsLeft) s").font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 104, height: 104)
                    Text("Quédate quieto y respira normal").font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Medir estrés")
        .onAppear { monitor.start(restingHR: store.snapshot?.restingHR ?? 60) }
        .onDisappear { if monitor.result == nil { monitor.stop() } }
    }
}
