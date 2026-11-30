import SwiftUI

@main
struct PulsoApp: App {
    var body: some Scene {
        WindowGroup {
            PhoneProbeView()
        }
    }
}

/// Phase 0 iPhone screen: Health permission + latest readings + signing expiry.
struct PhoneProbeView: View {
    @State private var heartRate = "--"
    @State private var restingHeartRate = "--"
    @State private var hrv = "--"
    @State private var status = "Toca \"Dar permiso a Salud\""

    var body: some View {
        NavigationStack {
            List {
                Section("Últimos datos de tu reloj") {
                    LabeledContent("Frecuencia cardiaca", value: "\(heartRate) bpm")
                    LabeledContent("FC en reposo", value: "\(restingHeartRate) bpm")
                    LabeledContent("HRV", value: "\(hrv) ms")
                }
                Section {
                    Button("Dar permiso a Salud") { Task { await load(askFirst: true) } }
                    Button("Actualizar") { Task { await load(askFirst: false) } }
                } footer: {
                    Text(status)
                }
                Section("Instalación") {
                    LabeledContent("Firma", value: ProvisionInfo.summary)
                }
            }
            .navigationTitle("Pulso · prueba")
        }
        .task { await load(askFirst: false) }
    }

    private func load(askFirst: Bool) async {
        guard HealthProbe.isAvailable else {
            status = "Salud no disponible en este dispositivo"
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
            status = hr == nil ? "Sin datos todavía. ¿Diste permiso?" : "Leído a las \(Date().formatted(date: .omitted, time: .shortened))"
        } catch {
            status = "Error: \(error.localizedDescription)"
        }
    }
}
