import Foundation
import SwiftData
import WidgetKit

enum GymConfig {
    /// Both values come from the GYM_* build settings via Info.plist.
    static var appGroup: String {
        Bundle.main.object(forInfoDictionaryKey: "GymAppGroup") as? String ?? "group.com.czzzzzz.GymTracker"
    }

    static var iCloudContainer: String {
        Bundle.main.object(forInfoDictionaryKey: "GymICloudContainer") as? String ?? "iCloud.com.czzzzzz.GymTracker"
    }

    static var isWidgetExtension: Bool {
        Bundle.main.bundleURL.pathExtension == "appex"
    }
}

enum WorkoutStore {
    /// One database file in the shared App Group folder, read by both the app
    /// and the widget. Only the app mirrors it to iCloud; the widget's writes
    /// are picked up and uploaded the next time the app runs.
    static let shared: ModelContainer = makeContainer(syncWithICloud: !GymConfig.isWidgetExtension)

    private static func makeContainer(syncWithICloud: Bool) -> ModelContainer {
        let schema = Schema([Workout.self])
        let cloud: ModelConfiguration.CloudKitDatabase = syncWithICloud ? .private(GymConfig.iCloudContainer) : .none
        let attempts: [ModelConfiguration] = [
            ModelConfiguration(schema: schema, groupContainer: .identifier(GymConfig.appGroup), cloudKitDatabase: cloud),
            // No iCloud capability yet (no signing team): keep working locally.
            ModelConfiguration(schema: schema, groupContainer: .identifier(GymConfig.appGroup), cloudKitDatabase: .none),
            ModelConfiguration(schema: schema, groupContainer: .none, cloudKitDatabase: .none),
        ]
        for config in attempts {
            if let container = try? ModelContainer(for: schema, configurations: config) {
                return container
            }
        }
        fatalError("Gym Tracker could not open its database")
    }

    // MARK: Reading

    static func latestByDay(_ workouts: [Workout]) -> [String: WorkoutType] {
        var newest: [String: Workout] = [:]
        for w in workouts where !w.day.isEmpty {
            if let current = newest[w.day], current.updatedAt >= w.updatedAt { continue }
            newest[w.day] = w
        }
        return newest.mapValues(\.type)
    }

    static func byDay(in context: ModelContext) throws -> [String: WorkoutType] {
        latestByDay(try context.fetch(FetchDescriptor<Workout>()))
    }

    /// The most recent workout on or before `today`, and what comes after it.
    static func upNext(_ byDay: [String: WorkoutType], today: String = Day.key(.now)) -> (last: WorkoutType, next: WorkoutType)? {
        guard let lastKey = byDay.keys.filter({ $0 <= today }).max(), let last = byDay[lastKey] else { return nil }
        return (last, last.next)
    }

    static func counts(_ byDay: [String: WorkoutType], inMonthOf month: Date) -> [WorkoutType: Int] {
        let prefix = Day.monthKey(month)
        var result: [WorkoutType: Int] = [.leg: 0, .push: 0, .pull: 0]
        for (day, type) in byDay where day.hasPrefix(prefix) {
            result[type, default: 0] += 1
        }
        return result
    }

    // MARK: Writing

    /// Workouts logged on the Gym Tracker website before the app existed.
    private static let websiteLog: [String: WorkoutType] = [
        "2026-10-24": .pull,
    ]

    /// Copies the website log in once, without overwriting days already logged here.
    static func importWebsiteLogOnce(in context: ModelContext) {
        let flag = "importedWebsiteLog"
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        let existing = (try? byDay(in: context)) ?? [:]
        for (day, type) in websiteLog where existing[day] == nil {
            context.insert(Workout(day: day, type: type))
        }
        if (try? context.save()) != nil {
            UserDefaults.standard.set(true, forKey: flag)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Logs `type` on `day`, or clears the day when `type` is nil.
    static func set(_ type: WorkoutType?, on day: String, in context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.day == day }))
        existing.forEach { context.delete($0) }
        if let type {
            context.insert(Workout(day: day, type: type))
        }
        try context.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
