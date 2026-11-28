//
//  HealthWorkouts.swift
//  Legend
//
//  Challenges → Your Workouts (iPhone and iPad): your recent workouts from Apple Health, newest first, and each one's
//  route on a map when it has one (walks, runs, rides and hikes your Apple Watch or the Workout app recorded).
//
//  REM: amber 001.6.2, his word 2026-11-06: "both apps milestones is just where the user can write about it" — workout
//  REM: routes go in both apps; Rep Crew "shows the route map after a workout (025)". Amber 025 / 025.1, his word
//  REM: 2026-11-06: "yes read routes from health no live tracking" — no Start button and no GPS of Legend's own (battery);
//  REM: the Watch or Apple's Workout app records the route, and Legend reads the finished route from Health.
//  REM: Routes are asked for in the same one Health pop-up (HealthSets.readTypes).
//

#if os(iOS)
import CoreLocation
import HealthKit
import MapKit
import SwiftUI

struct HealthWorkoutsScreen: View {
    @State private var workouts: [HKWorkout] = []
    @State private var loaded = false

    var body: some View {
        List {
            if loaded && workouts.isEmpty {
                EmptyLine("Workouts your Apple Watch or the Workout app saves to Health show up here, with their route on a map. If you have some, open the Health app, tap your picture, then Apps, then \(Client.appName), and turn on Workouts and Workout Routes.", icon: "figure.walk")
            }
            ForEach(workouts, id: \.uuid) { workout in
                NavigationLink { WorkoutRouteScreen(workout: workout) } label: { row(workout) }
            }
        }
        .navigationTitle("Your Workouts")
        .task { await load() }
        .refreshable { await load() }
    }

    private func row(_ workout: HKWorkout) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(WorkoutNames.name(workout.workoutActivityType)).font(AppFont.bodyBold)
            Text("\(workout.startDate.formatted(date: .abbreviated, time: .shortened)) · \(Duration.seconds(workout.duration).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))")
                .font(AppFont.body).foregroundStyle(.secondary)
            Text(workout.sourceRevision.source.name).font(AppFont.body).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func load() async {
        if HealthSets.savingStatus != .notDetermined { await HealthSets.ask() }
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout()], sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 50)
        workouts = (try? await descriptor.result(for: HealthSets.store)) ?? []
        loaded = true
    }
}

private struct WorkoutRouteScreen: View {
    let workout: HKWorkout
    @State private var points: [CLLocationCoordinate2D] = []
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(workout.startDate.formatted(date: .complete, time: .shortened)).font(AppFont.body).foregroundStyle(.secondary)
                .padding(.horizontal)
            if points.count > 1 {
                Map(initialPosition: .automatic) {
                    MapPolyline(coordinates: points).stroke(ButtonBlue.filled, lineWidth: 5)
                    if let first = points.first { Marker("Start", systemImage: "flag.fill", coordinate: first).tint(.green) }
                    if let last = points.last { Marker("End", systemImage: "flag.checkered", coordinate: last) }
                }
                .accessibilityLabel("Route map, \(points.count) points")
            } else if loaded {
                EmptyLine("This workout has no route. Routes come from outdoor walks, runs, rides and hikes recorded on your Apple Watch or iPhone.", icon: "map")
                    .padding()
                Spacer()
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(WorkoutNames.name(workout.workoutActivityType))
        .task { await load() }
    }

    private func load() async {
        let routes = (try? await HKAnchoredObjectQueryDescriptor(
            predicates: [.workoutRoute(HKQuery.predicateForObjects(from: workout))], anchor: nil).result(for: HealthSets.store))?
            .addedSamples ?? []
        var all: [CLLocationCoordinate2D] = []
        for route in routes {
            let query = HKWorkoutRouteQueryDescriptor(route)
            if let stream = try? query.results(for: HealthSets.store) {
                do { for try await location in stream { all.append(location.coordinate) } } catch {}
            }
        }
        points = all
        loaded = true
    }
}

enum WorkoutNames {
    static func name(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .walking: "Walk"
        case .running: "Run"
        case .cycling: "Bike Ride"
        case .hiking: "Hike"
        case .swimming: "Swim"
        case .yoga: "Yoga"
        case .rowing: "Rowing"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Strength"
        case .flexibility: "Stretching"
        case .stairClimbing: "Stairs"
        case .jumpRope: "Jump Rope"
        case .cardioDance: "Dance"
        default: "Workout"
        }
    }
}
#endif
