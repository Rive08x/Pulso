import Foundation
import HealthKit
import PulsoCore

struct ChartPoint: Codable, Equatable, Identifiable, Sendable {
    var id: Date { date }
    let date: Date
    let value: Double
}

struct PartValue: Codable, Equatable, Identifiable, Sendable {
    var id: String { name }
    let name: String
    let value: String
    let goodness: Double
}

/// Everything the screens show for today, computed from HealthKit with PulsoCore.
struct DaySnapshot: Codable, Equatable, Sendable {
    var updated = Date()
    var calibrating = true

    var recovery: Int?
    var zone: Zone?
    var recoveryParts: [PartValue] = []
    var hrv: Double?
    var restingHR: Double?

    var energy: Int?
    var energyPoints: [ChartPoint] = []
    var energySleep = 0.0
    var energyRest = 0.0
    var energyActivity = 0.0
    var energyStress = 0.0

    var strain = 0
    var acwr: Double?

    var sleepScore: Int?
    var sleepAsleep: Double?
    var sleepNeed: Double?
    var sleepDebt: Double?
    var sleepDeep = 0.0
    var sleepREM = 0.0
    var sleepCore = 0.0
    var sleepAwake = 0.0
    var bedtime: Double?

    var stress: Int?
    var stressPoints: [ChartPoint] = []

    var eaten = Nutrients.zero
    var targets = MacroTargets(kcal: 2800, protein: 150, carbs: 340, fat: 68)
    var waterMl = 0.0
    var waterGoalMl = 3000.0
    var levelAdvice: String?
    var levelStep = 0

    var coach = "Abre Pulso en tu iPhone para empezar."

    var proteinLeft: Int { max(0, targets.protein - Int(eaten.protein.rounded())) }
    var kcalLeft: Int { max(0, targets.kcal - Int(eaten.kcal.rounded())) }

    static let placeholder: DaySnapshot = {
        var s = DaySnapshot()
        s.calibrating = false
        s.recovery = 82; s.zone = .green; s.energy = 79; s.strain = 12; s.sleepScore = 88; s.stress = 28
        s.eaten = Nutrients(kcal: 980, protein: 55, carbs: 110, fat: 30)
        s.targets = MacroTargets(kcal: 2950, protein: 150, carbs: 380, fat: 68)
        s.coach = "Recuperación alta: hoy toca Pierna A. Dale pesado. Te faltan 95 g de proteína."
        s.recoveryParts = [PartValue(name: "VFC (HRV)", value: "61 ms", goodness: 1.1), PartValue(name: "FC reposo", value: "53 lpm", goodness: 0.9),
                           PartValue(name: "Respiración", value: "14.1 rpm", goodness: 0), PartValue(name: "Temp. muñeca", value: "-0.1 °C", goodness: 0)]
        s.sleepAsleep = 452; s.sleepNeed = 470; s.sleepDebt = 65; s.bedtime = 22 * 60 + 40
        s.sleepDeep = 72; s.sleepREM = 101; s.sleepCore = 279; s.sleepAwake = 19
        s.energySleep = 57; s.energyRest = 2; s.energyActivity = 6; s.energyStress = 3
        let t0 = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-2 * 3600)
        let e: [Double] = [34, 31, 33, 40, 48, 57, 65, 72, 79, 85, 88, 86, 81, 80, 79]
        s.energyPoints = e.enumerated().map { ChartPoint(date: t0.addingTimeInterval(Double($0.offset) * 2700), value: $0.element) }
        let st: [Double] = [18, 20, 25, 40, 55, 48, 30, 26, 28]
        let t1 = Calendar.current.startOfDay(for: Date()).addingTimeInterval(6.5 * 3600)
        s.stressPoints = st.enumerated().map { ChartPoint(date: t1.addingTimeInterval(Double($0.offset) * 1300), value: $0.element) }
        return s
    }()
}

enum Engine {
    struct Context: Sendable {
        var profile: Profile
        var routineName: String?
        var trainedToday: Bool
        var restDay: Bool = false
        var creatineDone: Bool? = nil
    }

    static func trimp(of w: HKWorkout, restingHR: Double, maxHR: Double, sex: Sex) -> Double {
        guard let avg = w.statistics(for: HK.q(.heartRate))?.averageQuantity()?.doubleValue(for: HK.bpm) else {
            return w.duration / 60 * 0.5
        }
        let s = [HRSample(date: w.startDate, bpm: avg), HRSample(date: w.endDate, bpm: avg)]
        return Strain.trimp(samples: s, restingHR: restingHR, maxHR: maxHR, sex: sex, maxGapMinutes: 600)
    }

    static func compute(_ ctx: Context, now: Date = Date()) async -> DaySnapshot {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let windowStart = today.addingTimeInterval(-6 * 3600)          // 18:00 yesterday
        let d60 = cal.date(byAdding: .day, value: -60, to: today)!
        let d8 = cal.date(byAdding: .day, value: -8, to: today)!

        async let hrvDailyT = try? HK.series(.heartRateVariabilitySDNN, from: d60, unit: HK.ms, sum: false)
        async let rhrDailyT = try? HK.series(.restingHeartRate, from: d60, unit: HK.bpm, sum: false)
        async let respDailyT = try? HK.series(.respiratoryRate, from: d60, unit: HK.bpm, sum: false)
        async let tempT = try? HK.samples(.appleSleepingWristTemperature, from: d60, unit: HK.celsius)
        async let segsT = try? HK.sleepSegments(days: 16)
        async let hrT = try? HK.samples(.heartRate, from: windowStart, to: now, unit: HK.bpm)
        async let hrvRecentT = try? HK.samples(.heartRateVariabilitySDNN, from: now.addingTimeInterval(-36 * 3600), unit: HK.ms)
        async let stepsT = try? HK.series(.stepCount, from: windowStart, to: now, interval: DateComponents(minute: 15), unit: .count(), sum: true)
        async let workoutsT = try? HK.workouts(days: 29)
        async let basalT = try? HK.series(.basalEnergyBurned, from: d8, to: today, unit: HK.kcal, sum: true)
        async let activeT = try? HK.series(.activeEnergyBurned, from: d8, to: today, unit: HK.kcal, sum: true)
        async let kcalT = try? HK.total(.dietaryEnergyConsumed, from: today, unit: HK.kcal)
        async let protT = try? HK.total(.dietaryProtein, from: today, unit: HK.gram)
        async let carbT = try? HK.total(.dietaryCarbohydrates, from: today, unit: HK.gram)
        async let fatT = try? HK.total(.dietaryFatTotal, from: today, unit: HK.gram)
        async let waterT = try? HK.total(.dietaryWater, from: today, unit: HK.ml)
        async let weightsT = try? HK.samples(.bodyMass, from: cal.date(byAdding: .day, value: -30, to: today)!, unit: HK.kg)

        let hrvDaily = await hrvDailyT ?? [], rhrDaily = await rhrDailyT ?? [], respDaily = await respDailyT ?? []
        let temps = await tempT ?? [], segs = await segsT ?? [], hr = await hrT ?? [], hrvRecent = await hrvRecentT ?? []
        let steps = await stepsT ?? [], workouts = await workoutsT ?? []
        let basal = await basalT ?? [], active = await activeT ?? [], weights = await weightsT ?? []

        var s = DaySnapshot()
        var profile = ctx.profile
        if let w = weights.last?.value { profile.weightKg = w }

        // Baselines exclude today.
        let past = { (xs: [QSample]) in xs.filter { $0.start < today }.map(\.value) }
        let baselines = RecoveryBaselines(hrvDaily: past(hrvDaily), rhrDaily: past(rhrDaily), respDaily: past(respDaily))
        s.calibrating = baselines.isCalibrating

        // Sleep
        let nights = HK.nights(segs, calendar: cal)
        let lastNight = nights.last(where: { $0.day == today })?.night
        let previous = nights.filter { $0.day < today }.suffix(7)
        let restingHR = rhrDaily.last?.value ?? baselines.restingHR?.median ?? 60
        let maxHR = Strain.maxHR(age: profile.age, observed: hr.map(\.value).max())
        let trimpByDay = Dictionary(grouping: workouts) { cal.startOfDay(for: $0.startDate) }
            .mapValues { $0.reduce(0) { $0 + trimp(of: $1, restingHR: restingHR, maxHR: maxHR, sex: profile.sex) } }
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        let debt = Sleep.debt(asleepLast7: previous.map { $0.night.asleep }, need: Sleep.defaultNeed)
        let need = Sleep.need(debt7: debt, strainYesterday: trimpByDay[yesterday].map { Strain.score(trimp: $0) })
        s.sleepNeed = need
        s.sleepDebt = debt
        s.bedtime = Sleep.suggestedBedtime(typicalWakes: nights.suffix(14).compactMap { $0.night.wake }, need: need, calendar: cal)
        if let n = lastNight {
            s.sleepScore = Sleep.score(night: n, need: need, typicalBedtimes: previous.compactMap { $0.night.bedtime }, calendar: cal)
            s.sleepAsleep = n.asleep
            s.sleepDeep = n.deep; s.sleepREM = n.rem; s.sleepCore = n.core; s.sleepAwake = n.awake
        }

        // Recovery: HRV measured during last night if possible.
        var hrv: Double?
        if let n = lastNight, let b = n.bedtime, let w = n.wake {
            hrv = Stats.mean(hrvRecent.filter { $0.start >= b && $0.start <= w }.map(\.value))
        }
        if hrv == nil { hrv = Stats.mean(hrvRecent.filter { $0.start > now.addingTimeInterval(-24 * 3600) }.map(\.value)) }
        let rhrToday = rhrDaily.last(where: { $0.start >= today })?.value
        let respToday = respDaily.last(where: { $0.start >= today })?.value
        var tempDelta: Double?
        if let last = temps.last, last.end > now.addingTimeInterval(-24 * 3600),
           let med = Stats.median(temps.dropLast().map(\.value)) {
            tempDelta = last.value - med
        }
        s.hrv = hrv
        s.restingHR = rhrToday
        if let r = Recovery.compute(RecoveryInputs(hrvMs: hrv, restingHR: rhrToday, sleepScore: s.sleepScore.map { Double($0) },
                                                   respiratoryRate: respToday, wristTempDelta: tempDelta), baselines: baselines) {
            s.recovery = r.score
            s.zone = r.zone
            s.recoveryParts = r.parts.map { PartValue(name: $0.name, value: $0.value, goodness: $0.goodness) }
        }

        // Buckets from 18:00 yesterday to now.
        let asleepSegs = segs.filter { $0.stage.isAsleep && $0.end > windowStart }
        let workoutSpans = workouts.filter { $0.endDate > windowStart }.map { ($0.startDate, $0.endDate) }
        var buckets: [Bucket] = []
        var t = windowStart
        var hi = 0
        while t < now {
            let end = t.addingTimeInterval(Bucket.length)
            var slot: [HRSample] = []
            while hi < hr.count && hr[hi].start < end {
                if hr[hi].start >= t { slot.append(HRSample(date: hr[hi].start, bpm: hr[hi].value)) }
                hi += 1
            }
            let st = steps.first { $0.start <= t && $0.end > t }?.value ?? 0
            let mid = t.addingTimeInterval(Bucket.length / 2)
            buckets.append(Bucket(start: t, avgHR: Stats.mean(slot.map(\.bpm)), steps: st,
                                  trimp: Strain.trimp(samples: slot, restingHR: restingHR, maxHR: maxHR, sex: profile.sex),
                                  asleep: asleepSegs.contains { $0.start <= mid && $0.end > mid },
                                  inWorkout: workoutSpans.contains { $0.0 <= mid && $0.1 > mid }))
            t = end
        }
        let hrvZ = hrv.flatMap { h in baselines.lnHRV?.z(log(h)) }
        if !buckets.isEmpty, !hr.isEmpty {
            let e = Energy.simulate(buckets: buckets, start: 45, restingHR: restingHR, recovery: s.recovery.map { Double($0) }, hrvZ: hrvZ)
            s.energy = e.current
            s.energyPoints = e.points.map { ChartPoint(date: $0.date, value: $0.value) }
            s.energySleep = e.sleepRecharge; s.energyRest = e.restRecharge
            s.energyActivity = e.activityDrain; s.energyStress = e.stressDrain
        }

        // Strain and load
        let trimpToday = buckets.filter { $0.start >= today }.reduce(0) { $0 + $1.trimp }
        s.strain = Int(Strain.score(trimp: trimpToday).rounded())
        let daily = (0..<28).reversed().map { i -> Double in
            let day = cal.date(byAdding: .day, value: -i, to: today)!
            return i == 0 ? trimpToday : (trimpByDay[day] ?? 0)
        }
        s.acwr = Strain.acwr(daily: daily)

        // Stress (today, awake, still)
        let stressPts = buckets.filter { $0.start >= today }.compactMap { b -> ChartPoint? in
            Stress.bucket(b, restingHR: restingHR, hrvZ: hrvZ).map { ChartPoint(date: b.start, value: $0) }
        }
        s.stressPoints = stressPts
        if let recent = Stats.mean(stressPts.suffix(4).map(\.value)) { s.stress = Int(recent.rounded()) }

        // Food
        s.eaten = Nutrients(kcal: await kcalT ?? 0, protein: await protT ?? 0, carbs: await carbT ?? 0, fat: await fatT ?? 0)
        s.waterMl = await waterT ?? 0
        let tdee = Nutrition.tdee(avgBasal: Stats.mean(basal.map(\.value)), avgActive: Stats.mean(active.map(\.value)), profile: profile)
        let adj = Nutrition.weeklyAdjustment(weights: weights.map { (date: $0.start, kg: $0.value) }, goal: profile.goal, now: now)
        s.targets = profile.customTargets ?? Nutrition.targets(tdee: tdee, profile: profile, adjustment: adj, trainingDay: ctx.routineName != nil)
        s.waterGoalMl = profile.waterGoalMl ?? 3000
        if profile.customTargets != nil, let a = BulkLevel.advice(weights: weights.map { (date: $0.start, kg: $0.value) }, start: profile.bulkStart, now: now) {
            s.levelAdvice = a.text
            s.levelStep = a.step
        }

        let trained = ctx.trainedToday || workouts.contains { $0.startDate >= today && $0.workoutActivityType == .traditionalStrengthTraining }
        s.coach = Coach.message(CoachInput(recovery: s.recovery, zone: s.zone, acwr: s.acwr, sleepDebtMinutes: debt,
                                           routineName: ctx.routineName, trainedToday: trained, proteinLeft: s.proteinLeft,
                                           hour: cal.component(.hour, from: now), calibrating: s.calibrating,
                                           bedtime: s.bedtime.map { Sleep.clock(minutesAfterMidnight: $0) },
                                           restDay: ctx.restDay, creatineDone: ctx.creatineDone))
        s.updated = now
        return s
    }
}
