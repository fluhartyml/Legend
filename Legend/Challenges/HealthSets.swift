//
//  HealthSets.swift
//  Legend
//
//  Apple Health for challenges: each timed set in Start Routine is saved to Health as a workout of its kind,
//  with its real start and end. Health reads only workouts, so a set another app already recorded (an Apple
//  Watch workout) isn't saved twice.
//
//  REM: amber line 001, his word 2026-11-06: setup screens "why Health, why Motion, why photos, each with a check mark
//  REM: once granted, before Apple's pop-up appears" (IMG_0775). Brought over from Rep Crew (SetTimer.swift, HealthSets)
//  REM: by the merge ruling 2026-11-08 ("legend bbs is the tie breaker"). Rep Crew stays frozen at 231.
//  REM: Only what Legend uses is asked for: save workouts, read workouts, and (001.6) the three Health cards. Rep Crew also reads energy, heart rate,
//  REM: steps, distance and water for screens Legend doesn't have yet; each joins this list with its screen (no
//  REM: placeholders). Line 001.6's Exercise Minutes, Flights Climbed and VO2 max ride on the 005 Home cards.
//  REM: iPhone and iPad only: the Mac and Apple TV have no Health store.
//  REM: Never invent time or calories: the workout carries the set's real start and end and nothing else.
//

#if os(iOS)
import HealthKit

enum HealthSets {
    static let store = HKHealthStore()
    /// Workouts from Start Routine; body mass from Log Weight (amber 174).
    static let shareTypes: Set<HKSampleType> = [HKObjectType.workoutType(), HKQuantityType(.bodyMass)]
    /// Read only to find a workout another app already saved for the same set. Asked in the same pop-up as saving.
    /// Exercise Minutes, Flights Climbed and VO₂ max feed the Health cards (amber 001.6, HealthCards.swift).
    static let readTypes: Set<HKObjectType> = [HKObjectType.workoutType(), HKQuantityType(.appleExerciseTime),
                                               HKQuantityType(.flightsClimbed), HKQuantityType(.vo2Max),
                                               HKSeriesType.workoutRoute(), HKQuantityType(.bodyMass),   // 001.6.2 / 025 route maps
                                               HKQuantityType(.dietaryWater),   // amber 227 water challenge
                                               HKQuantityType(.heartRate),   // amber 239 heart rate per set
                                               HKQuantityType(.activeEnergyBurned)]   // amber 238 calories of matched workouts

    static var available: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Apple's one Health question. It shows once; after that Apple answers without asking.
    static func ask() async {
        guard available else { return }
        try? await store.requestAuthorization(toShare: shareTypes, read: readTypes)
    }

    /// Whether Legend may SAVE workouts. Apple never tells an app whether it may READ (a "no" just looks like no data).
    static var savingStatus: HKAuthorizationStatus {
        available ? store.authorizationStatus(for: HKObjectType.workoutType()) : .notDetermined
    }

    /// The Health workout type for an exercise, by its name. Anything not named here stays strength training.
    /// REM: Rep Crew tester feedback, 2026-10-25: a walk "logged it in my fitness app as Traditional Strength Training."
    static func activityType(for exercise: String) -> HKWorkoutActivityType {
        let name = exercise.lowercased()
        let kinds: [(words: [String], type: HKWorkoutActivityType)] = [
            (["walk", "steps"], .walking), (["run", "jog", "sprint"], .running), (["hike"], .hiking),
            (["swim"], .swimming), (["bike", "cycl", "spin"], .cycling), (["rowing", "erg"], .rowing),
            (["yoga"], .yoga), (["jump rope", "skip"], .jumpRope), (["stair", "step up"], .stairClimbing),
            (["stretch", "mobility"], .flexibility), (["dance"], .cardioDance),
        ]
        // Whole words by their start ("walking" matches walk; "bent-over rows" is NOT rowing), phrases as written.
        let words = name.split { !$0.isLetter }.map(String.init)
        func has(_ key: String) -> Bool { key.contains(" ") ? name.contains(key) : words.contains { $0.hasPrefix(key) } }
        return kinds.first { $0.words.contains(where: has) }?.type ?? .traditionalStrengthTraining
    }

    /// True when another app's workout already covers most of this set.
    /// REM: Rep Crew feedback, same day: "he was also tracking it on his Apple Watch, so it duplicated the workout."
    static func anotherAppRecorded(start: Date, end: Date) async -> Bool {
        let mine = Bundle.main.bundleIdentifier ?? "com.sandbox.legendapp"
        let window = HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-60), end: end.addingTimeInterval(60))
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(window)], sortDescriptors: [], limit: 20)
        guard let workouts = try? await descriptor.result(for: store) else { return false }
        let length = max(end.timeIntervalSince(start), 1)
        return workouts.contains { workout in
            guard !workout.sourceRevision.source.bundleIdentifier.hasPrefix(mine) else { return false }
            let overlap = min(end, workout.endDate).timeIntervalSince(max(start, workout.startDate))
            return overlap >= length * 0.5
        }
    }

    /// Saves one set as a workout of its kind. False when Health is unavailable or saving is off; the set is
    /// logged in Legend either way. True without saving when another app already recorded it.
    static func save(start: Date, end: Date, exercise: String, amount: Int) async -> Bool {
        guard available else { return false }
        do {
            try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
            guard savingStatus == .sharingAuthorized else { return false }
            if await anotherAppRecorded(start: start, end: end) { return true }
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = activityType(for: exercise)
            let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
            try await builder.beginCollection(at: start)
            try await builder.addMetadata([HKMetadataKeyWorkoutBrandName: "Legend", "Exercise": exercise, "Amount": amount])
            try await builder.endCollection(at: end)
            return try await builder.finishWorkout() != nil
        } catch {
            return false
        }
    }

    /// Today's water in Health, in whole ounces; nil when there's none or you said no.
    /// REM: amber 227 (Rep Crew 631f1cd). Health has only the water someone logs there; the Watch doesn't measure it.
    static func waterToday() async -> Int? {
        guard available else { return nil }
        try? await store.requestAuthorization(toShare: shareTypes, read: readTypes)
        let today = HKQuery.predicateForSamples(withStart: Calendar.current.startOfDay(for: .now), end: .now)
        let descriptor = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(.dietaryWater), predicate: today),
                                                     options: .cumulativeSum)
        guard let value = try? await descriptor.result(for: store)?.sumQuantity()?.doubleValue(for: .fluidOunceUS()) else { return nil }
        let ounces = Int(value.rounded())
        return ounces > 0 ? ounces : nil
    }
}
#endif
