import SwiftUI
import HealthKit

/// Phase 0 screen: proves the app installs, gets Health permission, reads data and streams live HR.
struct ProbeView: View {
    @StateObject private var live = LiveHeartRate()
    @State private var heartRate = "--"
    @State private var restingHeartRate = "--"
    @State private var hrv = "--"
    @State private var status = "Toca \"Permiso Salud\""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Pulso · prueba")
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(.cyan)

                metric("FC", heartRate, "bpm", .red)
                metric("FC reposo", restingHeartRate, "bpm", .pink)
                metric("HRV", hrv, "ms", .green)

                Button {
                    if live.isRunning { live.stop() } else { live.start() }
                } label: {
                    Label(live.isRunning ? "\(Int(live.bpm)) bpm · Parar" : "FC en vivo",
                          systemImage: "heart.fill")
                }
                .tint(.red)

                Button("Permiso Salud") {
                    Task { await load(askFirst: true) }
                }
                .tint(.cyan)

                Text(live.error ?? status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(ProvisionInfo.summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .task { await load(askFirst: false) }
    }

    private func metric(_ title: String, _ value: String, _ unit: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.footnote).foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .foregroundStyle(color)
            Text(unit).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func load(askFirst: Bool) async {
        guard HealthProbe.isAvailable else {
            status = "Salud no disponible"
            return
        }
        do {
            if askFirst { try await HealthProbe.requestAuthorization() }
            let hr = try await HealthProbe.latest(.heartRate, unit: HealthProbe.bpm)
            let rhr = try await HealthProbe.latest(.restingHeartRate, unit: HealthProbe.bpm)
            let variability = try await HealthProbe.latest(.heartRateVariabilitySDNN, unit: HealthProbe.ms)
            heartRate = HealthProbe.format(hr)
            restingHeartRate = HealthProbe.format(rhr)
            hrv = HealthProbe.format(variability)
            status = hr == nil ? "Sin datos aún (¿diste permiso?)" : "OK · \(Date().formatted(date: .omitted, time: .shortened))"
        } catch {
            status = "Error: \(error.localizedDescription)"
        }
    }
}
