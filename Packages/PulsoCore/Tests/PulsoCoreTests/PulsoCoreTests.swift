import XCTest
@testable import PulsoCore

final class StatsTests: XCTestCase {
    func testMedianAndBaseline() {
        XCTAssertEqual(Stats.median([3, 1, 2]), 2)
        XCTAssertEqual(Stats.median([4, 1, 2, 3]), 2.5)
        let b = Baseline([50, 52, 48, 51, 49], minSpread: 0.5)!
        XCTAssertEqual(b.median, 50)
        XCTAssertGreaterThan(b.z(55), 2)
        XCTAssertTrue(b.isCalibrating)
    }
}

final class RecoveryTests: XCTestCase {
    let base = RecoveryBaselines(hrvDaily: Array(repeating: 50, count: 30).enumerated().map { 50 + Double($0.offset % 5) - 2 },
                                 rhrDaily: Array(repeating: 56, count: 30).enumerated().map { 56 + Double($0.offset % 3) - 1 },
                                 respDaily: Array(repeating: 14.2, count: 30))

    func testGoodDayIsGreen() {
        let r = Recovery.compute(RecoveryInputs(hrvMs: 62, restingHR: 52, sleepScore: 88), baselines: base)!
        XCTAssertEqual(r.zone, .green)
        XCTAssertFalse(r.calibrating)
    }

    func testBadDayIsRed() {
        let r = Recovery.compute(RecoveryInputs(hrvMs: 35, restingHR: 63, sleepScore: 45, wristTempDelta: 0.9), baselines: base)!
        XCTAssertEqual(r.zone, .red)
    }

    func testNormalDayAround60() {
        let r = Recovery.compute(RecoveryInputs(hrvMs: 50, restingHR: 56, sleepScore: 75), baselines: base)!
        XCTAssert((50...70).contains(r.score), "score \(r.score)")
    }
}

final class StrainTests: XCTestCase {
    func testTrimpGrowsWithIntensity() {
        let start = Date()
        func session(_ bpm: Double) -> [HRSample] {
            (0...60).map { HRSample(date: start.addingTimeInterval(Double($0) * 60), bpm: bpm) }
        }
        let easy = Strain.trimp(samples: session(110), restingHR: 55, maxHR: 195, sex: .male)
        let hard = Strain.trimp(samples: session(160), restingHR: 55, maxHR: 195, sex: .male)
        XCTAssertGreaterThan(hard, easy * 2)
        XCTAssert((40...95).contains(Strain.score(trimp: hard)))
    }

    func testACWR() {
        let steady = Array(repeating: 100.0, count: 28)
        XCTAssertEqual(Strain.acwr(daily: steady)!, 1, accuracy: 0.001)
        let spike = Array(repeating: 50.0, count: 21) + Array(repeating: 150.0, count: 7)
        XCTAssertGreaterThan(Strain.acwr(daily: spike)!, 1.5)
    }
}

final class SleepTests: XCTestCase {
    func testNightSummary() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        func seg(_ a: Double, _ b: Double, _ s: SleepStage) -> SleepSegment {
            SleepSegment(start: t0.addingTimeInterval(a * 60), end: t0.addingTimeInterval(b * 60), stage: s)
        }
        let n = SleepNight(segments: [seg(0, 90, .core), seg(90, 150, .deep), seg(150, 155, .awake),
                                      seg(155, 250, .rem), seg(250, 450, .core)])
        XCTAssertEqual(n.asleep, 445)
        XCTAssertEqual(n.interruptions, 1)
        let score = Sleep.score(night: n, need: 480, typicalBedtimes: [])
        XCTAssert((70...95).contains(score), "score \(score)")
        XCTAssertEqual(Sleep.format(minutes: 452), "7 h 32 m")
    }
}

final class EnergyTests: XCTestCase {
    func testSleepRechargesAndDayDrains() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        var b: [Bucket] = []
        for i in 0..<32 { b.append(Bucket(start: t0.addingTimeInterval(Double(i) * 900), avgHR: 52, steps: 0, trimp: 0, asleep: true, inWorkout: false)) }
        for i in 32..<96 { b.append(Bucket(start: t0.addingTimeInterval(Double(i) * 900), avgHR: 75, steps: 300, trimp: 0.5, asleep: false, inWorkout: false)) }
        let r = Energy.simulate(buckets: b, start: 30, restingHR: 55, recovery: 70, hrvZ: 0)
        let wake = r.points[31].value
        XCTAssertGreaterThan(wake, 70)
        XCTAssertLessThan(Double(r.current), wake - 25)
    }

    func testStressOnlyWhenStill() {
        let moving = Bucket(start: Date(), avgHR: 110, steps: 900, trimp: 2, asleep: false, inWorkout: false)
        XCTAssertNil(Stress.bucket(moving, restingHR: 55, hrvZ: nil))
        let tense = Bucket(start: Date(), avgHR: 85, steps: 10, trimp: 0, asleep: false, inWorkout: false)
        XCTAssertGreaterThan(Stress.bucket(tense, restingHR: 55, hrvZ: -1)!, 75)
    }
}

final class NutritionTests: XCTestCase {
    func testTargetsForGain() {
        let t = Nutrition.targets(tdee: 2700, profile: .example, trainingDay: false)
        XCTAssertEqual(t.protein, 150)
        XCTAssertEqual(t.fat, 68)
        XCTAssert((2850...2950).contains(t.kcal))
    }

    func testAdaptiveAddsWhenNotGaining() {
        let now = Date()
        let flat = (0..<14).map { (date: now.addingTimeInterval(-Double($0) * 86_400), kg: 75.0) }
        XCTAssertEqual(Nutrition.weeklyAdjustment(weights: flat, goal: .gain, now: now), 100)
        let fast = (0..<14).map { (date: now.addingTimeInterval(-Double($0) * 86_400), kg: 75.0 - Double($0) * 0.1) }
        XCTAssertEqual(Nutrition.weeklyAdjustment(weights: fast, goal: .gain, now: now), -100)
    }
}

final class FoodTests: XCTestCase {
    let db = FoodDatabase.shared

    func testDatabaseLoads() {
        XCTAssertGreaterThan(db.items.count, 150)
        XCTAssertEqual(db.search("pastor").first?.name, "Taco al pastor")
        XCTAssertEqual(db.search("coca").first?.name, "Refresco de cola")
        XCTAssertEqual(db.search("pollo asado").first?.name, "Pechuga de pollo asada")
    }

    func testParseDictation() {
        let p = FoodParser.parse("dos tacos de pastor y una coca", db: db)
        XCTAssertEqual(p.count, 2)
        XCTAssertEqual(p[0].item.name, "Taco al pastor")
        XCTAssertEqual(p[0].quantity, 2)
        XCTAssertEqual(p[1].item.name, "Refresco de cola")
        XCTAssertEqual(p[0].nutrients.kcal, 2 * 85 * 2.10, accuracy: 0.5)
    }

    func testParseUnitsAndGrams() {
        let p = FoodParser.parse("150 gramos de pollo, 1 taza de arroz, medio aguacate, 3 huevos", db: db)
        XCTAssertEqual(p.count, 4)
        XCTAssertEqual(p[0].grams, 150)
        XCTAssertEqual(p[1].item.name, "Arroz blanco")
        XCTAssertEqual(p[1].grams, 160)
        XCTAssertEqual(p[2].item.name, "Aguacate")
        XCTAssertEqual(p[3].quantity, 3)
        XCTAssertEqual(p[3].item.name, "Huevo")
    }

    func testParseScoopAndOrden() {
        let p = FoodParser.parse("un scoop de proteina con una orden de tacos de bistec", db: db)
        XCTAssertEqual(p.first?.item.name, "Proteína whey")
        XCTAssertEqual(p.first?.nutrients.protein ?? 0, 24, accuracy: 0.1)
        XCTAssertEqual(p.last?.portion.name, "orden")
    }

    func testSuggestionsPreferTimeOfDay() {
        let cal = Calendar(identifier: .gregorian)
        let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 8))!
        let eggs = db.search("huevo")[0], tacos = db.search("pastor")[0]
        var h: [FoodLogEntry] = []
        for d in 1...10 {
            h.append(FoodLogEntry(item: eggs, portion: eggs.defaultPortion, quantity: 3, date: now.addingTimeInterval(-Double(d) * 86_400)))
            h.append(FoodLogEntry(item: tacos, portion: tacos.defaultPortion, quantity: 4, date: now.addingTimeInterval(-Double(d) * 86_400 + 12 * 3600)))
        }
        XCTAssertEqual(FoodSuggestions.rank(history: h, now: now, calendar: cal).first?.name, "Huevo")
    }
}

final class GymTests: XCTestCase {
    let squat = RoutineExercise(exerciseId: "squat", sets: 3, repMin: 6, repMax: 8)

    func testDoubleProgressionAddsWeight() {
        let day = Date().addingTimeInterval(-3 * 86_400)
        let h = (0..<3).map { _ in LoggedSet(exerciseId: "squat", weight: 80, reps: 8, rpe: 8, date: day) }
        let s = Progression.suggest(for: squat, exercise: ExerciseLibrary.byId("squat"), history: h, zone: .green)
        XCTAssertEqual(s.weight, 82.5)
        XCTAssertEqual(s.reps, 6)
    }

    func testStaysAndAddsRepWhenShort() {
        let day = Date().addingTimeInterval(-3 * 86_400)
        let h = [8, 7, 6].map { LoggedSet(exerciseId: "squat", weight: 80, reps: $0, date: day) }
        let s = Progression.suggest(for: squat, exercise: ExerciseLibrary.byId("squat"), history: h, zone: .green)
        XCTAssertEqual(s.weight, 80)
        XCTAssertEqual(s.reps, 7)
        XCTAssertEqual(s.lastTime.count, 3)
    }

    func testRedZoneDropsASet() {
        let s = Progression.suggest(for: squat, exercise: nil, history: [], zone: .red)
        XCTAssertEqual(s.sets, 2)
    }

    func testPlatesAndWarmups() {
        XCTAssertEqual(Progression.plates(for: 100), [25, 15])
        XCTAssertEqual(Progression.warmups(for: 100, exercise: ExerciseLibrary.byId("squat")).map(\.weight), [50, 70, 85])
    }

    func testRoutineTextParser() {
        let r = RoutineTextParser.parse("Press de banca 4x6-8 80kg\nRemo con barra 3x10\nMáquina rara 3 x 12")
        XCTAssertEqual(r.exercises.count, 3)
        XCTAssertEqual(r.exercises[0].exerciseId, "bench")
        XCTAssertEqual(r.exercises[0].repMax, 8)
        XCTAssertEqual(r.exercises[0].startWeight, 80)
        XCTAssertEqual(r.customExercises.count, 1)
    }

    func testMuscleRecovery() {
        let log = WorkoutLog(routineName: "Pierna", start: Date().addingTimeInterval(-3 * 3600), end: Date().addingTimeInterval(-2 * 3600),
                             sets: (0..<8).map { _ in LoggedSet(exerciseId: "squat", weight: 80, reps: 8) })
        let f = MuscleRecovery.freshness(logs: [log], lookup: ExerciseLibrary.byId)
        XCTAssertLessThan(f[.quads]!, 20)
        XCTAssertEqual(f[.chest]!, 100)
    }

    func testCoach() {
        let m = Coach.message(CoachInput(recovery: 82, zone: .green, routineName: "Pierna A", proteinLeft: 95, hour: 9))
        XCTAssertEqual(m, "Recuperación alta: hoy toca Pierna A. Dale pesado. Te faltan 95 g de proteína.")
    }
}

final class PlanTests: XCTestCase {
    let cal = Calendar(identifier: .gregorian)

    func testStackNeedsTwoSessionsAtTop() {
        let re = RoutineExercise(exerciseId: "m-leg-ext", sets: 3, repMin: 10, repMax: 15)
        let e = ExerciseLibrary.byId("m-leg-ext")
        let d1 = Date().addingTimeInterval(-7 * 86_400), d2 = Date().addingTimeInterval(-3 * 86_400)
        let one = (0..<3).map { _ in LoggedSet(exerciseId: "m-leg-ext", weight: 100, reps: 15, date: d2, unit: .lb) }
        let s1 = Progression.suggest(for: re, exercise: e, history: one, zone: .green)
        XCTAssertEqual(s1.weight, 100)
        let two = one + (0..<3).map { _ in LoggedSet(exerciseId: "m-leg-ext", weight: 100, reps: 15, date: d1, unit: .lb) }
        let s2 = Progression.suggest(for: re, exercise: e, history: two, zone: .green)
        XCTAssertEqual(s2.weight, 110)
        XCTAssertEqual(s2.reps, 10)
    }

    func testFixedDumbbellsProgressWithoutWeight() {
        let re = RoutineExercise(exerciseId: "m-lateral", sets: 3, repMin: 12, repMax: 15)
        let h = (0..<3).map { _ in LoggedSet(exerciseId: "m-lateral", weight: 15, reps: 15, date: Date().addingTimeInterval(-86_400), unit: .lb) }
        let s = Progression.suggest(for: re, exercise: ExerciseLibrary.byId("m-lateral"), history: h, zone: .green)
        XCTAssertEqual(s.weight, 15)
        XCTAssertTrue(s.note?.contains("4 s") == true)
    }

    func testRoutineByWeekday() {
        let tuesday = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 10))!
        let wednesday = cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 10))!
        XCTAssertEqual(Routine.forToday(RoutinePresets.alvaro, next: 0, date: tuesday, calendar: cal)?.name, "Pierna A")
        XCTAssertNil(Routine.forToday(RoutinePresets.alvaro, next: 0, date: wednesday, calendar: cal))
        XCTAssertTrue(RoutinePresets.alvaro.allSatisfy { r in r.exercises.allSatisfy { r.exercise($0.exerciseId) != nil } })
    }

    func testPlanCombosResolve() {
        let combos = PlanDefaults.combos()
        XCTAssertEqual(combos.count, 10)
        XCTAssertTrue(combos.allSatisfy { !$0.items.isEmpty })
        XCTAssertEqual(combos.first { $0.name.hasPrefix("14:30") }?.items.count, 6)
        XCTAssertEqual(combos[0].nutrients.kcal, 1050, accuracy: 1)
    }

    func testLbVolumeAndLevelAdvice() {
        XCTAssertEqual(LoggedSet(exerciseId: "x", weight: 100, reps: 10, unit: .lb).volume, 453.6, accuracy: 0.1)
        let now = Date()
        let flat = (0..<10).map { (date: now.addingTimeInterval(-Double($0) * 86_400), kg: 60.0) }
        let start = now.addingTimeInterval(-21 * 86_400)
        XCTAssertEqual(BulkLevel.advice(weights: flat, start: start, now: now)?.step, 1)
    }
}

final class MealPlanTests: XCTestCase {
    let cal = Calendar(identifier: .gregorian)

    func testPlansHitTheBulkTargets() {
        for plan in [PlanDefaults.schoolDay(), PlanDefaults.freeDay()] {
            XCTAssertTrue(plan.slots.allSatisfy { !$0.items.isEmpty })
            XCTAssert((3800...4050).contains(plan.nutrients.kcal), "kcal \(plan.nutrients.kcal)")
            XCTAssertGreaterThan(plan.nutrients.protein, 180)
            XCTAssertFalse(plan.slots.flatMap(\.items).contains { $0.name.lowercased().contains("atún") })
        }
        XCTAssertEqual(PlanDefaults.schoolDay().slots.map(\.clock), ["6:00", "9:30", "12:20", "14:15", "17:00", "20:30"])
    }

    func testDayTypeAndCurrentMeal() {
        var c = SchoolCalendar()
        let tue = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 10))!
        let sat = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 10))!
        XCTAssertEqual(c.dayType(tue, calendar: cal), .school)
        XCTAssertEqual(c.dayType(sat, calendar: cal), .free)
        c.noSchool.insert(SchoolCalendar.key(tue, calendar: cal))
        XCTAssertEqual(c.dayType(tue, calendar: cal), .free)

        let plan = PlanDefaults.schoolDay()
        XCTAssertEqual(plan.current(minutes: 9 * 60 + 40, eatenNames: [])?.name, "Molletes")
        XCTAssertEqual(plan.current(minutes: 9 * 60 + 40, eatenNames: ["Molletes"])?.name, "Licuado y desayuno")
        XCTAssertEqual(plan.next(after: 9 * 60 + 40)?.name, "Barrita")
    }
}

final class Version2Tests: XCTestCase {
    func testPlanUpgradeKeepsWeightsAndFixesTheMachine() {
        // The plan as it was saved on the watch before v2.
        var old = RoutinePresets.alvaro
        let sunday = old.firstIndex { $0.name.hasPrefix("Domingo") }!
        old[sunday].exercises = [
            RoutineExercise(exerciseId: "m-lateral", sets: 4, repMin: 12, repMax: 15, startWeight: 15),
            RoutineExercise(exerciseId: "m-cable-curl", sets: 3, repMin: 10, repMax: 12),
            RoutineExercise(exerciseId: "m-reverse-pec", sets: 3, repMin: 12, repMax: 15),
        ]
        let new = RoutinePresets.upgradeToV2(old)
        let ids = new[sunday].exercises.map(\.exerciseId)
        XCTAssertEqual(ids, ["m-chest-press", "m-lateral", "m-overhead-tri", "m-rear-fly"])
        XCTAssertEqual(new[sunday].exercises[1].startWeight, 15)
        XCTAssertFalse(new.flatMap(\.exercises).contains { $0.exerciseId == "m-reverse-pec" })
        XCTAssertTrue(RoutinePresets.alvaro.allSatisfy { r in r.exercises.allSatisfy { r.exercise($0.exerciseId) != nil } })
        XCTAssertEqual(RoutinePresets.upgrade(new, from: RoutinePresets.planVersion), new)
        // Swapping at home only offers home exercises.
        let alts = ExerciseLibrary.alternatives(to: ExerciseLibrary.byId("m-rear-fly")!)
        XCTAssertTrue(alts.allSatisfy { $0.id.hasPrefix("m-") })
    }

    func testWeeklyVolumeOfThePlan() {
        var sets: [Muscle: Double] = [:]
        for r in RoutinePresets.alvaro {
            for re in r.exercises {
                guard let e = r.exercise(re.exerciseId) else { continue }
                sets[e.primary, default: 0] += Double(re.sets)
            }
        }
        XCTAssertGreaterThanOrEqual(sets[.chest] ?? 0, 10)
        XCTAssertGreaterThanOrEqual(sets[.hamstrings] ?? 0, 11)
        XCTAssertGreaterThanOrEqual(sets[.calves] ?? 0, 8)
        XCTAssertGreaterThanOrEqual(sets[.triceps] ?? 0, 7)
        XCTAssertGreaterThanOrEqual(sets[.biceps] ?? 0, 9)
        XCTAssertGreaterThanOrEqual(sets[.quads] ?? 0, 16)
        XCTAssertTrue(RoutinePresets.alvaro.allSatisfy { $0.estimatedMinutes <= 55 })
    }

    func testNoMuscleIsTrainedTwoDaysInARow() {
        func muscles(_ day: Int) -> Set<Muscle> {
            Set(RoutinePresets.alvaro.first { $0.weekdays == [day] }!.muscles.filter { ![.abs, .shoulders, .back].contains($0) })
        }
        for (a, b) in [(1, 2), (2, 3), (7, 1)] {
            XCTAssertTrue(muscles(a).isDisjoint(with: muscles(b)), "\(a)-\(b)")
        }
    }

    func testUpgradeToV3KeepsWeightsDaysAndAddedExercises() {
        func e(_ id: String, _ w: Double? = nil) -> RoutineExercise { RoutineExercise(exerciseId: id, sets: 3, repMin: 8, repMax: 12, startWeight: w) }
        let monday = Routine(name: "Torso A · Empuje", exercises: [e("m-chest-press", 110), e("m-pike"), e("ohp", 25), e("m-lateral", 15), e("shrug")], weekdays: [2])
        let thursday = Routine(name: "Torso B · Jalón", exercises: [e("m-pullup"), e("m-cable-row", 80), e("m-hammer", 15)], weekdays: [6])
        let leg = Routine(name: "Pierna A", exercises: [e("m-bulgarian", 15), e("m-leg-curl", 30)], weekdays: [3])
        let gym = Routine(name: "Torso A", exercises: [e("bench", 60)])
        let new = RoutinePresets.upgrade([monday, thursday, leg, gym], from: 2)

        XCTAssertEqual(new[0].id, monday.id)
        XCTAssertEqual(new[0].exercises.map(\.exerciseId),
                       ["m-chest-press", "ohp", "m-pecdeck", "m-lat-wide", "m-tri-rope", "m-lateral", "shrug"])
        XCTAssertEqual(new[0].exercises[0].startWeight, 110)
        XCTAssertEqual(new[0].exercises[1].startWeight, 25)
        XCTAssertEqual(new[1].weekdays, [6])
        XCTAssertEqual(new[1].name, "Torso B · Espalda y pecho")
        XCTAssertEqual(new[1].exercises.first { $0.exerciseId == "m-chest-press" }?.startWeight, 110)
        XCTAssertFalse(new[2].exercises.contains { ["m-leg-curl", "m-sl-rdl"].contains($0.exerciseId) })
        XCTAssertEqual(new[3], gym)
        XCTAssertEqual(RoutinePresets.upgrade(new, from: 3), new)
    }

    func testSearchShowsEveryMatchWithMacros() {
        let db = FoodDatabase.shared
        XCTAssertGreaterThan(db.items.count, 260)
        XCTAssertEqual(db.search("sopa knor").first?.name, "Sopa Knorr de fideo")
        XCTAssertEqual(db.search("huevo con chilaquiles").first?.name, "Chilaquiles con huevo")
        let tacos = db.search("taco")
        XCTAssertGreaterThan(tacos.count, 12)
        XCTAssertGreaterThan(db.search("huevo").count, 8)
        XCTAssertTrue(db.search("pastor")[0].macroLine.contains(" C · "))
    }

    func testMealIdeasFillWhatIsMissing() {
        XCTAssertGreaterThan(MealIdeas.library().count, 48)
        let left = Nutrients(kcal: 1200, protein: 70, carbs: 140, fat: 35)
        let s = MealIdeas.suggest(remaining: left, mealsLeft: 1, hour: 20, dislikes: Profile.defaultDislikes, lactoseFree: true)
        XCTAssertGreaterThanOrEqual(s.count, 5)
        XCTAssert((900...1500).contains(s[0].nutrients.kcal), "\(s[0].idea.name) \(s[0].nutrients.kcal)")
        XCTAssertGreaterThan(s[0].nutrients.protein, 45)
        XCTAssertFalse(s.contains { $0.idea.name.lowercased().contains("atún") })
        // Two meals left: aim at half.
        let half = MealIdeas.suggest(remaining: left, mealsLeft: 2, hour: 14)
        XCTAssert((400...800).contains(half[0].nutrients.kcal), "\(half[0].idea.name) \(half[0].nutrients.kcal)")
        XCTAssertTrue(MealIdeas.suggest(remaining: Nutrients(kcal: 60, protein: 2, carbs: 5, fat: 1), mealsLeft: 1, hour: 21).isEmpty)
    }
}

final class VoiceTests: XCTestCase {
    let db = FoodDatabase.shared

    func testWhatYouSayToSiri() {
        let a = FoodParser.parseDetailed("registra tres huevos con jamón", db: db)
        XCTAssertEqual(a.found.first?.item.name, "Huevos con jamón")
        XCTAssertEqual(a.found.first?.quantity, 3)
        XCTAssertEqual(a.found.first?.portion.name, "huevo")
        XCTAssert((400...520).contains(a.found[0].nutrients.kcal), "\(a.found[0].nutrients.kcal)")

        let b = FoodParser.parseDetailed("un plato de huevo con chilaquiles", db: db)
        XCTAssertEqual(b.found.first?.item.name, "Chilaquiles con huevo")
        XCTAssertEqual(b.found.first?.portion.name, "plato")

        let c = FoodParser.parseDetailed("me comí unas palomitas y una cerveza", db: db)
        XCTAssertEqual(c.found.map(\.item.name), ["Palomitas", "Cerveza"])
        XCTAssertTrue(c.missing.isEmpty)

        let d = FoodParser.parseDetailed("dos tacos de birria y un zzqx", db: db)
        XCTAssertEqual(d.found.first?.item.name, "Taco de birria")
        XCTAssertEqual(d.missing, ["un zzqx"])
        XCTAssertGreaterThan(db.items.count, 400)
    }

    func testShortVersion() {
        let r = RoutinePresets.alvaro[1].short
        XCTAssertEqual(r.exercises.count, 3)
        XCTAssertTrue(r.exercises.allSatisfy { $0.sets <= 2 })
    }
}
