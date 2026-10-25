import AppIntents
import SwiftData

/// Runs when a widget button is tapped. Logs today as the given type;
/// tapping the type that is already logged clears today instead.
struct LogWorkoutIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Today's Workout"
    static var description = IntentDescription("Marks today as Leg, Push or Pull. Choosing the type already logged clears today.")

    @Parameter(title: "Type")
    var type: WorkoutType

    init() {}

    init(type: WorkoutType) {
        self.type = type
    }

    func perform() async throws -> some IntentResult {
        let context = ModelContext(WorkoutStore.shared)
        let today = Day.key(.now)
        let current = try WorkoutStore.byDay(in: context)[today]
        try WorkoutStore.set(current == type ? nil : type, on: today, in: context)
        return .result()
    }
}
