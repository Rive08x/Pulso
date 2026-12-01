import SwiftUI
import PulsoCore

@main
struct PulsoWatchApp: App {
    @StateObject private var store = AppStore.shared
    @StateObject private var workout = WorkoutManager()

    init() { Sync.shared.start() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(workout)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var workout: WorkoutManager
    @Environment(\.scenePhase) private var phase
    @AppStorage("healthAsked") private var healthAsked = false
    @State private var page: Int = {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-page"), i + 1 < args.count { return Int(args[i + 1]) ?? 0 }
        return 0
    }()

    var body: some View {
        Group {
            if workout.isActive {
                WorkoutFlowView()
            } else if !healthAsked && !AppStore.demo {
                WelcomeView {
                    try? await HK.requestAuthorization()
                    healthAsked = true
                    await store.refresh()
                }
            } else {
                NavigationStack {
                    TabView(selection: $page) {
                        TodayPage().tag(0)
                        EnergyPage().tag(1)
                        RecoveryPage().tag(2)
                        SleepPage().tag(3)
                        StressPage().tag(4)
                        GymPage().tag(5)
                        FoodPage().tag(6)
                    }
                    .tabViewStyle(.verticalPage)
                }
            }
        }
        .task {
            if healthAsked || AppStore.demo { await store.refresh() }
            if AppStore.demo, ProcessInfo.processInfo.arguments.contains("-workout"), let r = store.todayRoutine {
                await workout.begin(r)
            }
        }
        .onChange(of: phase) { _, p in
            if p == .active, healthAsked { Task { await store.refresh() } }
        }
        .onOpenURL { url in
            // Complications: pulso://comida opens the food page, pulso://hoy the summary.
            switch url.host {
            case "comida": page = 6
            case "gym": page = 5
            default: page = 0
            }
        }
    }
}

struct WelcomeView: View {
    let onAllow: () async -> Void
    @State private var working = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Pulso").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundStyle(Palette.energy)
                Text("Para calcular tu energía, recuperación y estrés necesito leer tus datos de Salud. No salen de tu reloj.")
                    .font(.system(size: 14, design: .rounded))
                Button {
                    working = true
                    Task { await onAllow(); working = false }
                } label: {
                    Text(working ? "Un momento…" : "Dar permiso").bold().frame(maxWidth: .infinity)
                }
                .tint(Palette.energy)
                .disabled(working)
                Text(ProvisionInfo.summary).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
