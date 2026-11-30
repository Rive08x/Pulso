import Foundation
import HealthKit

/// Live heart rate through a workout session (~1 reading per second).
/// The gym logger and "Medir ahora" stress check will build on this.
final class LiveHeartRate: NSObject, ObservableObject {
    @Published var bpm: Double = 0
    @Published var isRunning = false
    @Published var error: String?

    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    func start() {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .mindAndBody
        configuration.locationType = .indoor
        do {
            let session = try HKWorkoutSession(healthStore: HealthProbe.store, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: HealthProbe.store, workoutConfiguration: configuration)
            session.delegate = self
            builder.delegate = self
            self.session = session
            self.builder = builder
            let start = Date()
            session.startActivity(with: start)
            builder.beginCollection(withStart: start) { _, _ in }
            isRunning = true
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    func stop() {
        session?.end()
        let builder = self.builder
        builder?.endCollection(withEnd: Date()) { _, _ in
            // Test session only: don't save it to Health.
            builder?.discardWorkout()
        }
        session = nil
        self.builder = nil
        isRunning = false
    }
}

extension LiveHeartRate: HKLiveWorkoutBuilderDelegate {
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let heartRate = HKQuantityType(.heartRate)
        guard collectedTypes.contains(heartRate),
              let value = workoutBuilder.statistics(for: heartRate)?.mostRecentQuantity()?.doubleValue(for: HealthProbe.bpm) else { return }
        DispatchQueue.main.async { self.bpm = value }
    }
}

extension LiveHeartRate: HKWorkoutSessionDelegate {
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {}

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async {
            self.error = error.localizedDescription
            self.isRunning = false
        }
    }
}
