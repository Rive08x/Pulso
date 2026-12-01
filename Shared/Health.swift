import Foundation
import HealthKit
import PulsoCore

struct QSample: Sendable {
    let start: Date
    let end: Date
    let value: Double
}

/// Every HealthKit read and write Pulso does, in one place.
enum HK {
    static let store = HKHealthStore()
    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    static let bpm = HKUnit.count().unitDivided(by: .minute())
    static let ms = HKUnit.secondUnit(with: .milli)
    static let kcal = HKUnit.kilocalorie()
    static let gram = HKUnit.gram()
    static let kg = HKUnit.gramUnit(with: .kilo)
    static let celsius = HKUnit.degreeCelsius()
    static let ml = HKUnit.literUnit(with: .milli)

    static func q(_ id: HKQuantityTypeIdentifier) -> HKQuantityType { HKQuantityType(id) }

    static var readTypes: Set<HKObjectType> {
        [q(.heartRate), q(.restingHeartRate), q(.heartRateVariabilitySDNN), q(.respiratoryRate),
         q(.activeEnergyBurned), q(.basalEnergyBurned), q(.stepCount), q(.bodyMass), q(.vo2Max),
         q(.dietaryEnergyConsumed), q(.dietaryProtein), q(.dietaryCarbohydrates), q(.dietaryFatTotal), q(.dietaryWater),
         q(.appleSleepingWristTemperature),
         HKCategoryType(.sleepAnalysis), HKObjectType.workoutType(),
         HKCharacteristicType(.dateOfBirth), HKCharacteristicType(.biologicalSex)]
    }

    static var shareTypes: Set<HKSampleType> {
        [HKObjectType.workoutType(), q(.activeEnergyBurned), q(.heartRate), q(.bodyMass),
         q(.dietaryEnergyConsumed), q(.dietaryProtein), q(.dietaryCarbohydrates), q(.dietaryFatTotal), q(.dietaryWater)]
    }

    static func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
    }

    // MARK: Generic reads

    static func samples(_ id: HKQuantityTypeIdentifier, from: Date, to: Date = Date(), unit: HKUnit) async throws -> [QSample] {
        let pred = HKQuery.predicateForSamples(withStart: from, end: to)
        let d = HKSampleQueryDescriptor(predicates: [.quantitySample(type: q(id), predicate: pred)],
                                        sortDescriptors: [SortDescriptor(\.startDate)])
        return try await d.result(for: store).map { QSample(start: $0.startDate, end: $0.endDate, value: $0.quantity.doubleValue(for: unit)) }
    }

    /// One value per interval (day by default): average for discrete types, sum for cumulative ones.
    static func series(_ id: HKQuantityTypeIdentifier, from: Date, to: Date = Date(), interval: DateComponents = DateComponents(day: 1),
                       unit: HKUnit, sum: Bool) async throws -> [QSample] {
        let pred = HKQuery.predicateForSamples(withStart: from, end: to)
        let d = HKStatisticsCollectionQueryDescriptor(predicate: .quantitySample(type: q(id), predicate: pred),
                                                      options: sum ? .cumulativeSum : .discreteAverage,
                                                      anchorDate: from, intervalComponents: interval)
        let collection = try await d.result(for: store)
        var out: [QSample] = []
        collection.enumerateStatistics(from: from, to: to) { st, _ in
            let quantity = sum ? st.sumQuantity() : st.averageQuantity()
            if let v = quantity?.doubleValue(for: unit) {
                out.append(QSample(start: st.startDate, end: st.endDate, value: v))
            }
        }
        return out
    }

    static func total(_ id: HKQuantityTypeIdentifier, from: Date, to: Date = Date(), unit: HKUnit) async throws -> Double {
        let pred = HKQuery.predicateForSamples(withStart: from, end: to)
        let d = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: q(id), predicate: pred), options: .cumulativeSum)
        return try await d.result(for: store)?.sumQuantity()?.doubleValue(for: unit) ?? 0
    }

    static func latest(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async throws -> QSample? {
        let d = HKSampleQueryDescriptor(predicates: [.quantitySample(type: q(id))],
                                        sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        return try await d.result(for: store).first.map { QSample(start: $0.startDate, end: $0.endDate, value: $0.quantity.doubleValue(for: unit)) }
    }

    // MARK: Sleep, workouts, profile

    static func sleepSegments(days: Int) async throws -> [SleepSegment] {
        let pred = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-Double(days) * 86_400), end: Date())
        let d = HKSampleQueryDescriptor(predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: pred)],
                                        sortDescriptors: [SortDescriptor(\.startDate)])
        let segs: [SleepSegment] = try await d.result(for: store).compactMap { s in
            guard let v = HKCategoryValueSleepAnalysis(rawValue: s.value) else { return nil }
            let stage: SleepStage
            switch v {
            case .inBed: stage = .inBed
            case .awake: stage = .awake
            case .asleepCore: stage = .core
            case .asleepDeep: stage = .deep
            case .asleepREM: stage = .rem
            case .asleepUnspecified: stage = .unspecified
            @unknown default: return nil
            }
            return SleepSegment(start: s.startDate, end: s.endDate, stage: stage)
        }
        // With Apple Watch stages present, drop unspecified samples from other sources to avoid double counting.
        let staged = segs.contains { $0.stage == .core || $0.stage == .deep || $0.stage == .rem }
        return staged ? segs.filter { $0.stage != .unspecified } : segs
    }

    /// Groups sleep into nights, keyed by the morning they end in.
    static func nights(_ segs: [SleepSegment], calendar: Calendar = .current) -> [(day: Date, night: SleepNight)] {
        let groups = Dictionary(grouping: segs) { calendar.startOfDay(for: $0.start.addingTimeInterval(12 * 3600)) }
        return groups.map { (day: $0.key, night: SleepNight(segments: $0.value)) }
            .filter { $0.night.asleep > 60 }
            .sorted { $0.day < $1.day }
    }

    static func workouts(days: Int) async throws -> [HKWorkout] {
        let pred = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-Double(days) * 86_400), end: Date())
        let d = HKSampleQueryDescriptor(predicates: [.workout(pred)], sortDescriptors: [SortDescriptor(\.startDate)])
        return try await d.result(for: store)
    }

    static func profileDefaults() -> (age: Int?, sex: Sex?) {
        var age: Int?
        var sex: Sex?
        if let dob = try? store.dateOfBirthComponents(), let y = dob.year {
            age = Calendar.current.component(.year, from: Date()) - y
        }
        if let s = try? store.biologicalSex().biologicalSex {
            sex = s == .female ? .female : (s == .male ? .male : nil)
        }
        return (age, sex)
    }

    // MARK: Food

    static let waterId = "agua-natural"

    static func saveFood(_ e: FoodLogEntry) async throws {
        if e.foodId == waterId {
            try await saveWater(ml: e.grams, date: e.date)
            return
        }
        let meta: [String: Any] = [HKMetadataKeyFoodType: e.name, "PulsoPortion": e.portionName,
                                   "PulsoQuantity": e.quantity, "PulsoGrams": e.grams, "PulsoFoodId": e.foodId ?? ""]
        func sample(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ v: Double) -> HKQuantitySample {
            HKQuantitySample(type: q(id), quantity: HKQuantity(unit: unit, doubleValue: max(0, v)), start: e.date, end: e.date, metadata: meta)
        }
        let objects: Set<HKSample> = [sample(.dietaryEnergyConsumed, kcal, e.nutrients.kcal),
                                      sample(.dietaryProtein, gram, e.nutrients.protein),
                                      sample(.dietaryCarbohydrates, gram, e.nutrients.carbs),
                                      sample(.dietaryFatTotal, gram, e.nutrients.fat)]
        let corr = HKCorrelation(type: HKCorrelationType(.food), start: e.date, end: e.date, objects: objects, metadata: meta)
        try await store.save(corr)
    }

    static func saveWater(ml: Double, date: Date = Date()) async throws {
        try await store.save(HKQuantitySample(type: q(.dietaryWater), quantity: HKQuantity(unit: self.ml, doubleValue: ml), start: date, end: date))
    }

    /// Foods logged in Health (by Pulso or any app that uses food correlations).
    static func foodHistory(days: Int) async throws -> [FoodLogEntry] {
        let pred = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-Double(days) * 86_400), end: Date())
        let d = HKSampleQueryDescriptor(predicates: [.correlation(type: HKCorrelationType(.food), predicate: pred)],
                                        sortDescriptors: [SortDescriptor(\.startDate)])
        return try await d.result(for: store).map { c in
            func v(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit) -> Double {
                (c.objects(for: q(id)).first as? HKQuantitySample)?.quantity.doubleValue(for: unit) ?? 0
            }
            let m = c.metadata ?? [:]
            let id = (m["PulsoFoodId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return FoodLogEntry(id: c.uuid, date: c.startDate, foodId: id,
                                name: m[HKMetadataKeyFoodType] as? String ?? "Comida",
                                portionName: m["PulsoPortion"] as? String ?? "porción",
                                quantity: (m["PulsoQuantity"] as? NSNumber)?.doubleValue ?? 1,
                                grams: (m["PulsoGrams"] as? NSNumber)?.doubleValue ?? 0,
                                nutrients: Nutrients(kcal: v(.dietaryEnergyConsumed, kcal), protein: v(.dietaryProtein, gram),
                                                     carbs: v(.dietaryCarbohydrates, gram), fat: v(.dietaryFatTotal, gram)))
        }
    }

    static func deleteFood(id: UUID) async throws {
        let d = HKSampleQueryDescriptor(predicates: [.correlation(type: HKCorrelationType(.food), predicate: HKQuery.predicateForObject(with: id))],
                                        sortDescriptors: [])
        guard let c = try await d.result(for: store).first else { return }
        var all: [HKObject] = c.objects.map { $0 as HKObject }
        all.append(c)
        try await store.delete(all)
    }

    static func saveWeight(kg: Double) async throws {
        try await store.save(HKQuantitySample(type: q(.bodyMass), quantity: HKQuantity(unit: self.kg, doubleValue: kg), start: Date(), end: Date()))
    }
}
