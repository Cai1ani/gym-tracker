import Foundation
import SwiftData

/// One logged gym day. CloudKit sync needs every property to have a default
/// and no unique constraints, so two devices can briefly hold two rows for the
/// same day; `WorkoutStore.latestByDay` keeps the newest one.
@Model
final class Workout {
    var day: String = ""
    var typeRaw: String = "push"
    var updatedAt: Date = Date()

    init(day: String, type: WorkoutType) {
        self.day = day
        self.typeRaw = type.rawValue
        self.updatedAt = Date()
    }

    var type: WorkoutType { WorkoutType(rawValue: typeRaw) ?? .push }
}
