import SwiftUI
import Charts
import PulsoCore

@main
struct PulsoApp: App {
    @StateObject private var store = AppStore.shared

    init() {
        Sync.shared.start()
        Reminders.setUp()
    }

    var body: some Scene {
        WindowGroup {
            PhoneRoot()
                .environmentObject(store)
                .tint(Palette.energy)
                .preferredColorScheme(.dark)
        }
    }
}

struct PhoneRoot: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.scenePhase) private var phase
    @AppStorage("healthAsked") private var healthAsked = false

    var body: some View {
        TabView {
            TodayTab().tabItem { Label("Hoy", systemImage: "bolt.heart") }
            FoodTab().tabItem { Label("Comida", systemImage: "fork.knife") }
            GymTab().tabItem { Label("Gym", systemImage: "dumbbell") }
            ProfileTab().tabItem { Label("Perfil", systemImage: "person.crop.circle") }
        }
        .sheet(isPresented: .constant(!healthAsked || !store.state.profileSet)) {
            OnboardingView(healthAsked: $healthAsked).interactiveDismissDisabled()
        }
        .task { if healthAsked { await store.refresh() } }
        .onChange(of: phase) { _, p in if p == .active, healthAsked { Task { await store.refresh() } } }
        .alert("Aviso", isPresented: Binding(get: { store.lastError != nil }, set: { if !$0 { store.lastError = nil } })) {
            Button("OK") { store.lastError = nil }
        } message: { Text(store.lastError ?? "") }
    }
}

// MARK: - Onboarding

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @Binding var healthAsked: Bool
    @State private var profile = Profile.example
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Pulso junta tu energía, recuperación, sueño, estrés, gym y comida en tu Apple Watch.")
                    if !healthAsked {
                        Button("Dar permiso a Salud") {
                            Task {
                                try? await HK.requestAuthorization()
                                healthAsked = true
                                let d = HK.profileDefaults()
                                if let a = d.age { profile.age = a }
                                if let s = d.sex { profile.sex = s }
                                if let w = try? await HK.latest(.bodyMass, unit: HK.kg) { profile.weightKg = w.value }
                            }
                        }
                    } else {
                        Label("Permiso de Salud listo", systemImage: "checkmark.circle.fill").foregroundStyle(Palette.recovery)
                    }
                }
                ProfileFields(profile: $profile)
                Section {
                    Button("Empezar") {
                        store.state.profile = profile
                        store.state.profileSet = true
                        Task {
                            _ = await Reminders.requestPermission()
                            await store.refresh()
                        }
                    }
                    .disabled(!healthAsked)
                }
            }
            .navigationTitle("Bienvenido")
            .onAppear {
                if !loaded { profile = store.state.profile; loaded = true }
            }
        }
    }
}

struct ProfileFields: View {
    @Binding var profile: Profile
    var body: some View {
        Section("Tú") {
            Picker("Sexo", selection: $profile.sex) { ForEach(Sex.allCases, id: \.self) { Text($0.label).tag($0) } }
            Stepper("Edad: \(profile.age)", value: $profile.age, in: 14...90)
            Stepper("Estatura: \(Int(profile.heightCm)) cm", value: $profile.heightCm, in: 130...220, step: 1)
            Stepper("Peso: \(String(format: "%.1f", profile.weightKg)) kg", value: $profile.weightKg, in: 35...200, step: 0.5)
            Picker("Objetivo", selection: $profile.goal) { ForEach(Goal.allCases, id: \.self) { Text($0.label).tag($0) } }
        }
    }
}

// MARK: - Today

struct Card<Content: View>: View {
    let title: String
    let color: Color
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.caption.weight(.heavy)).foregroundStyle(color).kerning(0.6)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.06)))
    }
}

struct TodayTab: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if let s = store.snapshot {
                        Card(title: "Hoy", color: Palette.energy) {
                            HStack(spacing: 16) {
                                ZStack {
                                    Ring(progress: Double(s.energy ?? 0) / 100, lineWidth: 12, style: Palette.energyGradient, track: Palette.energy)
                                    VStack(spacing: 0) {
                                        Text(s.energy.map { "\($0)" } ?? "—").font(.system(size: 36, weight: .heavy, design: .rounded))
                                        Text("Energía").font(.caption2.bold()).foregroundStyle(Palette.energy)
                                    }
                                }
                                .frame(width: 110, height: 110)
                                VStack(alignment: .leading, spacing: 6) {
                                    stat("Recuperación", s.recovery.map { "\($0) %" }, Palette.zone(s.zone))
                                    stat("Esfuerzo", "\(s.strain)", Palette.strain)
                                    stat("Sueño", s.sleepScore.map { "\($0)" }, Palette.sleep)
                                    stat("Estrés", s.stress.map { "\($0)" }, Palette.stress)
                                }
                            }
                            Text(s.coach).font(.body)
                            if s.calibrating { Text("Calibrando: los números mejoran con cada día de uso.").font(.footnote).foregroundStyle(.secondary) }
                        }
                        if s.energyPoints.count > 2 {
                            Card(title: "Energía del día", color: Palette.energy) {
                                PhoneChart(points: s.energyPoints, color: Palette.energy).frame(height: 140)
                            }
                        }
                        Card(title: "Recuperación", color: Palette.zone(s.zone)) {
                            ForEach(s.recoveryParts) { p in
                                LabeledContent(p.name, value: p.value)
                            }
                            if let a = s.acwr { LabeledContent("Carga 7/28 días", value: String(format: "%.2f · %@", a, Strain.formLabel(a))) }
                        }
                        Card(title: "Sueño", color: Palette.sleep) {
                            if let a = s.sleepAsleep { LabeledContent("Dormiste", value: Sleep.format(minutes: a)) }
                            if let n = s.sleepNeed { LabeledContent("Necesitas", value: Sleep.format(minutes: n)) }
                            if let d = s.sleepDebt { LabeledContent("Deuda 7 días", value: Sleep.format(minutes: d)) }
                            if let b = s.bedtime { LabeledContent("Dormir hoy", value: Sleep.clock(minutesAfterMidnight: b)) }
                        }
                        if s.stressPoints.count > 2 {
                            Card(title: "Estrés", color: Palette.stress) {
                                PhoneChart(points: s.stressPoints, color: Palette.stress).frame(height: 110)
                            }
                        }
                    } else {
                        ProgressView("Leyendo Salud…").padding(.top, 60)
                    }
                }
                .padding()
            }
            .refreshable { await store.refresh() }
            .navigationTitle("Pulso")
        }
    }

    func stat(_ label: String, _ value: String?, _ color: Color) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value ?? "—").bold().foregroundStyle(color)
        }
        .font(.subheadline)
    }
}

struct PhoneChart: View {
    let points: [ChartPoint]
    let color: Color
    var body: some View {
        Chart(points) { p in
            AreaMark(x: .value("Hora", p.date), y: .value("Valor", p.value))
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.4), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.catmullRom)
            LineMark(x: .value("Hora", p.date), y: .value("Valor", p.value))
                .foregroundStyle(color)
                .interpolationMethod(.catmullRom)
        }
        .chartYScale(domain: 0...100)
    }
}

// MARK: - Profile

struct ProfileTab: View {
    @EnvironmentObject var store: AppStore
    @State private var testing = false
    @State private var hevyStatus: String?

    var body: some View {
        NavigationStack {
            Form {
                ProfileFields(profile: $store.state.profile)
                PlanTargetsSection(profile: $store.state.profile)
                Section("Gym") {
                    Toggle("Descanso automático con vibración", isOn: $store.state.restTimerEnabled)
                    Toggle("Recordarme entrenar", isOn: $store.state.trainingReminders)
                    DatePicker("Hora de entrenar", selection: Binding(
                        get: { Calendar.current.startOfDay(for: Date()).addingTimeInterval(TimeInterval(store.state.trainingTime * 60)) },
                        set: { d in
                            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                            store.state.trainingTime = (c.hour ?? 18) * 60 + (c.minute ?? 0)
                        }), displayedComponents: .hourAndMinute)
                    NavigationLink("Mi semana (reporte para Claude)") { WeeklyReportView() }
                }
                Section {
                    SecureField("Llave de API de Hevy", text: $store.state.hevyKey)
                    Button(testing ? "Probando…" : "Probar y conectar") {
                        testing = true
                        Task {
                            do {
                                try await HevyClient(apiKey: store.state.hevyKey).validate()
                                await store.refreshHevyTemplates()
                                hevyStatus = "Conectado. Tus entrenamientos se mandarán a Hevy."
                            } catch {
                                hevyStatus = error.localizedDescription
                            }
                            testing = false
                        }
                    }
                    .disabled(store.state.hevyKey.isEmpty || testing)
                    if let h = hevyStatus { Text(h).font(.footnote) }
                } header: {
                    Text("Hevy (opcional)")
                } footer: {
                    Text("Necesita Hevy Pro: la llave está en hevy.com → Settings → Developer. Con ella importas tus rutinas y cada entrenamiento del reloj aparece en Hevy.")
                }
                Section("Salud") {
                    Label(ProvisionInfo.hasHealthKit ? "La firma trae permiso de Salud" : "La firma NO trae permiso de Salud: reinstala con el instalador nuevo",
                          systemImage: ProvisionInfo.hasHealthKit ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(ProvisionInfo.hasHealthKit ? Palette.recovery : Palette.amber)
                    Button("Pedir permiso de Salud otra vez") {
                        Task {
                            do { try await HK.requestAuthorization() } catch { store.lastError = error.localizedDescription }
                            await store.refresh()
                        }
                    }
                    Text("Si no sale la pantalla de permisos: app Salud → tu foto → Apps → Pulso → Activar todo.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Instalación") {
                    Text(ProvisionInfo.version)
                    Text(ProvisionInfo.summary)
                    Text("Si la firma vence, abre el instalador en tu compu para renovarla. No pierdes datos: todo vive en Salud.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Perfil")
            .onDisappear { Task { await store.refresh() } }
        }
    }
}

struct PlanTargetsSection: View {
    @Binding var profile: Profile

    var level: Int {
        guard let t = profile.customTargets else { return -1 }
        return BulkLevel.levels.firstIndex(of: t) ?? -1
    }

    var body: some View {
        Section {
            Toggle("Usar las metas de mi plan", isOn: Binding(
                get: { profile.customTargets != nil },
                set: { profile.customTargets = $0 ? BulkLevel.levels[1] : nil }))
            if profile.customTargets != nil {
                Picker("Nivel", selection: Binding(get: { max(0, level) }, set: { profile.customTargets = BulkLevel.levels[$0] })) {
                    Text("1 · 3,500").tag(0)
                    Text("2 · 3,900").tag(1)
                    Text("3 · 4,250").tag(2)
                }
                .pickerStyle(.segmented)
                if let t = profile.customTargets {
                    Text("\(t.kcal.grouped) kcal · \(t.protein) g proteína · \(t.carbs) g carbs · \(t.fat) g grasa").font(.footnote)
                }
            }
            Toggle("Sin lactosa", isOn: Binding(get: { profile.lactoseFree == true }, set: { profile.lactoseFree = $0 }))
            VStack(alignment: .leading, spacing: 4) {
                Text("No me gusta (separado por comas)").font(.caption).foregroundStyle(.secondary)
                TextField("atún, pescado…", text: Binding(
                    get: { profile.dislikeList.joined(separator: ", ") },
                    set: { profile.dislikes = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }))
            }
            Toggle("Creatina 5 g diario", isOn: Binding(get: { profile.creatineDaily == true }, set: { profile.creatineDaily = $0 }))
            Stepper("Agua: \(String(format: "%.2f", (profile.waterGoalMl ?? 3000) / 1000)) L",
                    value: Binding(get: { profile.waterGoalMl ?? 3000 }, set: { profile.waterGoalMl = $0 }), in: 1500...5000, step: 250)
        } header: {
            Text("Mi plan de comida")
        } footer: {
            Text("Primeros 2 meses: si subes menos de 0.5 kg por semana durante 2 semanas, sube un nivel. Después, menos de 0.25 kg.")
        }
    }
}
